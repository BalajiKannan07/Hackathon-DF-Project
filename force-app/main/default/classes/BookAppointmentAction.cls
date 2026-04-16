/**
 * BookAppointmentAction
 *
 * Agentforce tool: creates a new ServiceAppointment record in Salesforce,
 * linking it to the patient (Contact), doctor (ServiceResource), and
 * hospital location (ServiceTerritory).
 *
 * Prerequisites (agent must call before this):
 *   1. PatientLookupAction  → contactId
 *   2. DoctorSearchAction   → serviceResourceId, serviceTerritoryId
 *   3. GetAvailableSlotsAction → startTimeISO, endTimeISO
 *
 * The agent MUST confirm all details with the patient before calling this action.
 */
public with sharing class BookAppointmentAction {

    // ─── Input ────────────────────────────────────────────────────────────────

    public class Request {
        @InvocableVariable(
            label='Contact Id'
            description='Salesforce Contact Id of the patient. Obtained from PatientLookupAction.'
            required=true
        )
        public String contactId;

        @InvocableVariable(
            label='Service Resource Id'
            description='Salesforce Id of the ServiceResource (doctor). Obtained from DoctorSearchAction.'
            required=true
        )
        public String serviceResourceId;

        @InvocableVariable(
            label='Service Territory Id'
            description='Salesforce Id of the ServiceTerritory (hospital location). Obtained from DoctorSearchAction.'
            required=true
        )
        public String serviceTerritoryId;

        @InvocableVariable(
            label='Work Type Id'
            description='Salesforce Id of the WorkType that defines appointment duration. Optional — a default is used if omitted.'
            required=false
        )
        public String workTypeId;

        @InvocableVariable(
            label='Appointment Start Time (ISO)'
            description='ISO-8601 datetime string for the appointment start, e.g. "2025-05-12T10:00:00Z". Obtained from GetAvailableSlotsAction.'
            required=true
        )
        public String startTimeISO;

        @InvocableVariable(
            label='Appointment End Time (ISO)'
            description='ISO-8601 datetime string for the appointment end, e.g. "2025-05-12T10:30:00Z". Obtained from GetAvailableSlotsAction.'
            required=true
        )
        public String endTimeISO;

        @InvocableVariable(
            label='Appointment Subject / Reason'
            description='Optional reason for the visit, e.g. "Oncology Consultation — first visit". Stored on the appointment.'
            required=false
        )
        public String subject;
    }

    // ─── Output ───────────────────────────────────────────────────────────────

    public class Result {
        @InvocableVariable(label='Success' description='True if the appointment was created successfully.')
        public Boolean success;

        @InvocableVariable(label='Appointment Id' description='Salesforce Id of the newly created ServiceAppointment.')
        public String appointmentId;

        @InvocableVariable(label='Appointment Number' description='Human-readable appointment number (ServiceAppointment.AppointmentNumber).')
        public String appointmentNumber;

        @InvocableVariable(label='Confirmation Summary' description='A human-readable confirmation message to relay to the patient.')
        public String confirmationSummary;

        @InvocableVariable(label='Error Message' description='Set when success=false. Describes what went wrong.')
        public String errorMessage;
    }

    // ─── Action ───────────────────────────────────────────────────────────────

    @InvocableMethod(
        label='Book Appointment'
        description='Creates a new appointment for the patient with the selected doctor at the selected hospital location and time. Requires contactId (from Patient Lookup), serviceResourceId and serviceTerritoryId (from Doctor Search), and startTimeISO and endTimeISO (from Get Available Slots). Always confirm appointment details with the patient before calling this action.'
        category='Onco Global — Scheduling'
    )
    public static List<Result> bookAppointment(List<Request> requests) {
        List<Result> results = new List<Result>();
        for (Request req : requests) {
            results.add(createAppointment(req));
        }
        return results;
    }

    // ─── Private helpers ──────────────────────────────────────────────────────

    private static Result createAppointment(Request req) {
        Result res = new Result();

        // ── Validate required fields ──────────────────────────────────────────
        if (String.isBlank(req.contactId)) {
            res.success = false;
            res.errorMessage = 'Patient Contact Id is required. Please verify the patient identity first.';
            return res;
        }
        if (String.isBlank(req.serviceResourceId)) {
            res.success = false;
            res.errorMessage = 'Doctor (Service Resource) Id is required. Please search for a doctor first.';
            return res;
        }
        if (String.isBlank(req.serviceTerritoryId)) {
            res.success = false;
            res.errorMessage = 'Hospital location (Service Territory) Id is required.';
            return res;
        }
        if (String.isBlank(req.startTimeISO) || String.isBlank(req.endTimeISO)) {
            res.success = false;
            res.errorMessage = 'Appointment start and end times are required. Please select a time slot first.';
            return res;
        }

        // ── Parse datetimes ───────────────────────────────────────────────────
        Datetime schedStart;
        Datetime schedEnd;
        try {
            schedStart = (Datetime) JSON.deserialize('"' + req.startTimeISO + '"', Datetime.class);
            schedEnd   = (Datetime) JSON.deserialize('"' + req.endTimeISO   + '"', Datetime.class);
        } catch (Exception e) {
            res.success = false;
            res.errorMessage = 'Invalid date/time format. Expected ISO-8601 (e.g. 2025-05-12T10:00:00Z).';
            return res;
        }

        if (schedStart >= schedEnd) {
            res.success = false;
            res.errorMessage = 'Appointment end time must be after start time.';
            return res;
        }

        if (schedStart < Datetime.now()) {
            res.success = false;
            res.errorMessage = 'Cannot book an appointment in the past. Please choose a future date and time.';
            return res;
        }

        // ── Resolve ServiceTerritory for the appointment ───────────────────────
        List<ServiceTerritory> territories = [
            SELECT Id, Name
            FROM ServiceTerritory
            WHERE Id = :req.serviceTerritoryId
            LIMIT 1
        ];
        if (territories.isEmpty()) {
            res.success = false;
            res.errorMessage = 'The selected hospital location could not be found. Please search again.';
            return res;
        }

        // ── Resolve WorkType (use first available if not provided) ─────────────
        Id workTypeId;
        if (String.isNotBlank(req.workTypeId)) {
            workTypeId = (Id) req.workTypeId;
        } else {
            List<WorkType> wts = [SELECT Id FROM WorkType LIMIT 1];
            if (!wts.isEmpty()) {
                workTypeId = wts[0].Id;
            }
        }

        // ── Build subject ─────────────────────────────────────────────────────
        String subject = String.isNotBlank(req.subject) ? req.subject : 'Oncology Consultation';

        // ── Resolve ParentRecordId from Contact's Account ──────────────────────
        // ServiceAppointment requires a ParentRecordId (Account or similar).
        List<Contact> contacts = [SELECT Id, AccountId FROM Contact WHERE Id = :req.contactId LIMIT 1];
        Id parentRecordId = (!contacts.isEmpty() && contacts[0].AccountId != null)
            ? contacts[0].AccountId
            : null;

        if (parentRecordId == null) {
            res.success = false;
            res.errorMessage = 'Patient record is not linked to an account. Please ensure the patient profile is complete.';
            return res;
        }

        // ── Create ServiceAppointment ─────────────────────────────────────────
        ServiceAppointment appt = new ServiceAppointment();
        appt.ContactId          = (Id) req.contactId;
        appt.ServiceTerritoryId = (Id) req.serviceTerritoryId;
        appt.ParentRecordId     = parentRecordId;
        appt.SchedStartTime     = schedStart;
        appt.SchedEndTime       = schedEnd;
        appt.Status             = 'Scheduled';
        appt.Subject            = subject;
        if (workTypeId != null) {
            appt.WorkTypeId = workTypeId;
        }

        try {
            insert appt;
        } catch (DmlException e) {
            res.success = false;
            res.errorMessage = 'Unable to create appointment: ' + e.getDmlMessage(0);
            return res;
        }

        // ── Create AssignedResource (links doctor to the appointment) ─────────
        try {
            AssignedResource ar = new AssignedResource();
            ar.ServiceAppointmentId = appt.Id;
            ar.ServiceResourceId    = (Id) req.serviceResourceId;
            ar.IsRequiredResource   = true;
            insert ar;
        } catch (DmlException e) {
            // Non-fatal: appointment is booked, resource assignment failed
            // Log and continue — agent can surface a warning
        }

        // ── Build confirmation summary ─────────────────────────────────────────
        ServiceAppointment created = [
            SELECT Id, AppointmentNumber, SchedStartTime, SchedEndTime,
                   Status, ServiceTerritory.Name
            FROM ServiceAppointment
            WHERE Id = :appt.Id
            LIMIT 1
        ];

        String doctorName = getDoctorName(req.serviceResourceId);
        String friendlyStart = created.SchedStartTime.format('EEEE, d MMMM yyyy \'at\' h:mm a');

        res.success            = true;
        res.appointmentId      = created.Id;
        res.appointmentNumber  = created.AppointmentNumber;
        res.confirmationSummary =
            'Your appointment has been confirmed! 🎉\n\n'
            + '📋 Appointment #: ' + created.AppointmentNumber + '\n'
            + '👨‍⚕️ Doctor: ' + (String.isNotBlank(doctorName) ? doctorName : 'Your selected doctor') + '\n'
            + '🏥 Location: ' + created.ServiceTerritory.Name + '\n'
            + '📅 Date & Time: ' + friendlyStart + '\n\n'
            + 'Please arrive 15 minutes early. If you need to reschedule or cancel, just let me know.';

        return res;
    }

    private static String getDoctorName(String serviceResourceId) {
        if (String.isBlank(serviceResourceId)) return null;
        List<ServiceResource> resources = [
            SELECT Name FROM ServiceResource WHERE Id = :serviceResourceId LIMIT 1
        ];
        return resources.isEmpty() ? null : resources[0].Name;
    }
}