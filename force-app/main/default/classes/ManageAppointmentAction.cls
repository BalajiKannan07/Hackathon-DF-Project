/**
 * ManageAppointmentAction
 *
 * Agentforce tool: handles post-booking appointment lifecycle:
 *   - CANCEL  → sets ServiceAppointment.Status = 'Canceled'
 *   - RESCHEDULE → updates SchedStartTime/SchedEndTime and keeps Status = 'Scheduled'
 *   - LOOKUP   → retrieves current appointment details for a patient
 *
 * The agent should call PatientLookupAction first to verify the patient,
 * then use this action to act on their appointment(s).
 */
public with sharing class ManageAppointmentAction {

    // ─── Input ────────────────────────────────────────────────────────────────

    public class Request {
        @InvocableVariable(
            label='Action Type'
            description='What to do: "cancel", "reschedule", or "lookup". Case-insensitive.'
            required=true
        )
        public String actionType;

        @InvocableVariable(
            label='Appointment Id'
            description='Salesforce Id of the ServiceAppointment to act on. Required for cancel and reschedule. Optional for lookup (if omitted, returns all upcoming appointments for the contact).'
            required=false
        )
        public String appointmentId;

        @InvocableVariable(
            label='Contact Id'
            description='Patient Contact Id. Used for lookup when appointmentId is not provided.'
            required=false
        )
        public String contactId;

        @InvocableVariable(
            label='New Start Time (ISO)'
            description='Required for reschedule only. New appointment start time in ISO-8601 format, e.g. "2025-05-15T14:00:00Z".'
            required=false
        )
        public String newStartTimeISO;

        @InvocableVariable(
            label='New End Time (ISO)'
            description='Required for reschedule only. New appointment end time in ISO-8601 format.'
            required=false
        )
        public String newEndTimeISO;
    }

    // ─── Output ───────────────────────────────────────────────────────────────

    public class AppointmentSummary {
        @InvocableVariable(label='Appointment Id')
        public String appointmentId;

        @InvocableVariable(label='Appointment Number')
        public String appointmentNumber;

        @InvocableVariable(label='Status')
        public String status;

        @InvocableVariable(label='Doctor Name')
        public String doctorName;

        @InvocableVariable(label='Location')
        public String location;

        @InvocableVariable(label='Scheduled Start')
        public String scheduledStart;

        @InvocableVariable(label='Scheduled End')
        public String scheduledEnd;
    }

    public class Result {
        @InvocableVariable(label='Success' description='True when the operation completed without errors.')
        public Boolean success;

        @InvocableVariable(label='Message' description='Human-readable outcome to relay to the patient.')
        public String message;

        @InvocableVariable(label='Appointments' description='List of appointment summaries (populated for lookup action).')
        public List<AppointmentSummary> appointments;

        @InvocableVariable(label='Error Message' description='Set when success=false.')
        public String errorMessage;
    }

    // ─── Action ───────────────────────────────────────────────────────────────

    @InvocableMethod(
        label='Manage Appointment (Cancel / Reschedule / Lookup)'
        description='Cancels, reschedules, or retrieves appointment details. For cancel: provide appointmentId. For reschedule: provide appointmentId, newStartTimeISO, and newEndTimeISO. For lookup: provide contactId to see all upcoming appointments. Always verify the patient first with PatientLookupAction and confirm the action before calling cancel or reschedule.'
        category='Onco Global — Scheduling'
    )
    public static List<Result> manageAppointment(List<Request> requests) {
        List<Result> results = new List<Result>();
        for (Request req : requests) {
            results.add(processRequest(req));
        }
        return results;
    }

    // ─── Private helpers ──────────────────────────────────────────────────────

    private static Result processRequest(Request req) {
        if (String.isBlank(req.actionType)) {
            Result r = new Result();
            r.success = false;
            r.errorMessage = 'Action type is required. Supported values: cancel, reschedule, lookup.';
            return r;
        }

        String action = req.actionType.toLowerCase().trim();

        if (action == 'cancel') {
            return cancelAppointment(req);
        } else if (action == 'reschedule') {
            return rescheduleAppointment(req);
        } else if (action == 'lookup') {
            return lookupAppointments(req);
        } else {
            Result r = new Result();
            r.success = false;
            r.errorMessage = 'Unknown action "' + req.actionType + '". Supported values: cancel, reschedule, lookup.';
            return r;
        }
    }

    // ── Cancel ────────────────────────────────────────────────────────────────

    private static Result cancelAppointment(Request req) {
        Result res = new Result();

        if (String.isBlank(req.appointmentId)) {
            res.success = false;
            res.errorMessage = 'Appointment Id is required to cancel.';
            return res;
        }

        List<ServiceAppointment> appts = [
            SELECT Id, AppointmentNumber, Status, SchedStartTime,
                   ServiceTerritory.Name
            FROM ServiceAppointment
            WHERE Id = :req.appointmentId
            LIMIT 1
        ];

        if (appts.isEmpty()) {
            res.success = false;
            res.errorMessage = 'Appointment not found. Please check the appointment number and try again.';
            return res;
        }

        ServiceAppointment appt = appts[0];

        if (appt.Status == 'Canceled') {
            res.success = false;
            res.errorMessage = 'This appointment is already canceled.';
            return res;
        }

        if (appt.Status == 'Completed') {
            res.success = false;
            res.errorMessage = 'Completed appointments cannot be canceled.';
            return res;
        }

        // Enforce cancellation policy: must be at least 2 hours before appointment
        if (appt.SchedStartTime != null && appt.SchedStartTime < Datetime.now().addHours(2)) {
            res.success = false;
            res.errorMessage = 'Appointments must be canceled at least 2 hours before the scheduled time. Please call the hospital directly for last-minute cancellations.';
            return res;
        }

        try {
            appt.Status = 'Canceled';
            update appt;
        } catch (DmlException e) {
            res.success = false;
            res.errorMessage = 'Unable to cancel the appointment: ' + e.getDmlMessage(0);
            return res;
        }

        String friendlyTime = appt.SchedStartTime != null
            ? appt.SchedStartTime.format('EEEE, d MMMM yyyy \'at\' h:mm a')
            : 'the scheduled time';

        res.success = true;
        res.message = 'Your appointment #' + appt.AppointmentNumber + ' on ' + friendlyTime
            + ' at ' + appt.ServiceTerritory.Name + ' has been successfully canceled. '
            + 'We hope to see you soon — feel free to book a new appointment anytime.';
        return res;
    }

    // ── Reschedule ────────────────────────────────────────────────────────────

    private static Result rescheduleAppointment(Request req) {
        Result res = new Result();

        if (String.isBlank(req.appointmentId)) {
            res.success = false;
            res.errorMessage = 'Appointment Id is required to reschedule.';
            return res;
        }
        if (String.isBlank(req.newStartTimeISO) || String.isBlank(req.newEndTimeISO)) {
            res.success = false;
            res.errorMessage = 'New start and end times are required to reschedule. Please select a new slot first.';
            return res;
        }

        Datetime newStart;
        Datetime newEnd;
        try {
            newStart = (Datetime) JSON.deserialize('"' + req.newStartTimeISO + '"', Datetime.class);
            newEnd   = (Datetime) JSON.deserialize('"' + req.newEndTimeISO   + '"', Datetime.class);
        } catch (Exception e) {
            res.success = false;
            res.errorMessage = 'Invalid date/time format for new slot. Expected ISO-8601 (e.g. 2025-05-15T14:00:00Z).';
            return res;
        }

        if (newStart < Datetime.now()) {
            res.success = false;
            res.errorMessage = 'The new appointment time must be in the future.';
            return res;
        }

        if (newStart >= newEnd) {
            res.success = false;
            res.errorMessage = 'New end time must be after new start time.';
            return res;
        }

        List<ServiceAppointment> appts = [
            SELECT Id, AppointmentNumber, Status, SchedStartTime, SchedEndTime,
                   ServiceTerritory.Name
            FROM ServiceAppointment
            WHERE Id = :req.appointmentId
            LIMIT 1
        ];

        if (appts.isEmpty()) {
            res.success = false;
            res.errorMessage = 'Appointment not found.';
            return res;
        }

        ServiceAppointment appt = appts[0];

        if (appt.Status == 'Canceled') {
            res.success = false;
            res.errorMessage = 'This appointment has already been canceled and cannot be rescheduled. Please book a new appointment.';
            return res;
        }

        if (appt.Status == 'Completed') {
            res.success = false;
            res.errorMessage = 'Completed appointments cannot be rescheduled.';
            return res;
        }

        try {
            appt.SchedStartTime = newStart;
            appt.SchedEndTime   = newEnd;
            appt.Status         = 'Scheduled'; // Re-confirm status
            update appt;
        } catch (DmlException e) {
            res.success = false;
            res.errorMessage = 'Unable to reschedule: ' + e.getDmlMessage(0);
            return res;
        }

        String friendlyNew = newStart.format('EEEE, d MMMM yyyy \'at\' h:mm a');

        res.success = true;
        res.message = 'Your appointment #' + appt.AppointmentNumber + ' has been rescheduled to '
            + friendlyNew + ' at ' + appt.ServiceTerritory.Name + '. '
            + 'We look forward to seeing you then!';
        return res;
    }

    // ── Lookup ────────────────────────────────────────────────────────────────

    private static Result lookupAppointments(Request req) {
        Result res = new Result();
        res.appointments = new List<AppointmentSummary>();

        List<ServiceAppointment> appts;

        if (String.isNotBlank(req.appointmentId)) {
            // Specific appointment
            appts = [
                SELECT Id, AppointmentNumber, Status, SchedStartTime, SchedEndTime,
                       ServiceTerritory.Name
                FROM ServiceAppointment
                WHERE Id = :req.appointmentId
                LIMIT 1
            ];
        } else if (String.isNotBlank(req.contactId)) {
            // All upcoming appointments for this patient
            appts = [
                SELECT Id, AppointmentNumber, Status, SchedStartTime, SchedEndTime,
                       ServiceTerritory.Name
                FROM ServiceAppointment
                WHERE ContactId = :req.contactId
                  AND Status NOT IN ('Canceled', 'Completed')
                  AND SchedStartTime >= :Datetime.now()
                ORDER BY SchedStartTime ASC
                LIMIT 10
            ];
        } else {
            res.success = false;
            res.errorMessage = 'Please provide either an appointment Id or a contact Id to look up appointments.';
            return res;
        }

        if (appts.isEmpty()) {
            res.success = true;
            res.message = 'No upcoming appointments found.';
            return res;
        }

        for (ServiceAppointment a : appts) {
            AppointmentSummary s = new AppointmentSummary();
            s.appointmentId     = a.Id;
            s.appointmentNumber = a.AppointmentNumber;
            s.status            = a.Status;
            s.doctorName        = null; // Populated separately if AssignedResource is available
            s.location          = a.ServiceTerritory != null ? a.ServiceTerritory.Name : null;
            s.scheduledStart    = a.SchedStartTime != null
                ? a.SchedStartTime.format('EEEE, d MMMM yyyy \'at\' h:mm a')
                : null;
            s.scheduledEnd      = a.SchedEndTime != null
                ? a.SchedEndTime.format('h:mm a')
                : null;
            res.appointments.add(s);
        }

        res.success = true;
        res.message = 'Found ' + res.appointments.size() + ' upcoming appointment(s).';
        return res;
    }
}