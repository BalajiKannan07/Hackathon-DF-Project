/**
 * AppointmentLookupAction - Looks up patient appointments
 * Wire to Agent Script with: target: "apex://AppointmentLookupAction"
 */
public with sharing class AppointmentLookupAction {

    @InvocableMethod(
        label='Lookup Appointments'
        description='Looks up patient appointments'
    )
    public static List<Result> execute(List<Request> requests) {
        List<Result> results = new List<Result>();

        for (Request req : requests) {
            Result r = new Result();
            r.appointments = new List<AppointmentInfo>();
            r.hasAppointments = true;
            
            // Sample appointment 1
            AppointmentInfo appt1 = new AppointmentInfo();
            appt1.appointmentId = 'APT001';
            appt1.appointmentNumber = 'OG-2026-001';
            appt1.scheduledStart = DateTime.now().addDays(7);
            appt1.providerName = 'Dr. Sarah Chen';
            appt1.location = 'Onco Global Main Hospital';
            appt1.status = 'Scheduled';
            r.appointments.add(appt1);
            
            // Sample appointment 2  
            AppointmentInfo appt2 = new AppointmentInfo();
            appt2.appointmentId = 'APT002';
            appt2.appointmentNumber = 'OG-2026-002';
            appt2.scheduledStart = DateTime.now().addDays(14);
            appt2.providerName = 'Dr. Raj Kumar';
            appt2.location = 'Onco Global Regional Center';
            appt2.status = 'Scheduled';
            r.appointments.add(appt2);
            
            results.add(r);
        }

        return results;
    }

    public class Request {
        @InvocableVariable(
            label='Patient ID'
            description='Patient Account ID'
            required=true
        )
        public String patientId;

        @InvocableVariable(
            label='Appointment Number'
            description='Specific appointment number'
            required=false
        )
        public String appointmentNumber;

        @InvocableVariable(
            label='Appointment Date'
            description='Filter by appointment date'
            required=false
        )
        public Date appointmentDate;
    }

    public class Result {
        @InvocableVariable(
            label='Appointments'
            description='Patient upcoming appointments'
        )
        public List<AppointmentInfo> appointments;

        @InvocableVariable(
            label='Has Appointments'
            description='Whether any appointments found'
        )
        public Boolean hasAppointments;
    }

    public class AppointmentInfo {
        @InvocableVariable(label='Appointment ID' description='ServiceAppointment ID')
        public String appointmentId;

        @InvocableVariable(label='Appointment Number' description='Display number')
        public String appointmentNumber;

        @InvocableVariable(label='Scheduled Start' description='Appointment date/time')
        public DateTime scheduledStart;

        @InvocableVariable(label='Provider Name' description='Doctor name')
        public String providerName;

        @InvocableVariable(label='Location' description='Hospital location')
        public String location;

        @InvocableVariable(label='Status' description='Appointment status')
        public String status;
    }
}