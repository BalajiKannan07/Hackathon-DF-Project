/**
 * DoctorSearchAction - Searches for healthcare providers by specialty, condition, location
 * Wire to Agent Script with: target: "apex://DoctorSearchAction"
 */
public with sharing class DoctorSearchAction {

    @InvocableMethod(
        label='Search Doctors'
        description='Searches for healthcare providers matching specialty, condition, or location criteria'
    )
    public static List<Result> execute(List<Request> requests) {
        List<Result> results = new List<Result>();

        for (Request req : requests) {
            Result r = new Result();
            
            // Return sample doctor data for demonstration
            r.doctors = new List<DoctorInfo>();
            r.hasResults = true;
            
            // Sample doctor 1
            DoctorInfo doc1 = new DoctorInfo();
            doc1.doctorId = 'SAMPLE001';
            doc1.doctorName = 'Dr. Sarah Chen';
            doc1.specialty = req.specialty != null ? req.specialty : 'Medical Oncology';
            doc1.location = 'Onco Global Main Hospital';
            doc1.availability = 'Next available: Tomorrow 2:00 PM';
            doc1.rating = 4.8;
            r.doctors.add(doc1);
            
            // Sample doctor 2
            DoctorInfo doc2 = new DoctorInfo();
            doc2.doctorId = 'SAMPLE002';
            doc2.doctorName = 'Dr. Raj Kumar';
            doc2.specialty = req.specialty != null ? req.specialty : 'Surgical Oncology';
            doc2.location = 'Onco Global Regional Center';
            doc2.availability = 'Next available: Friday 10:00 AM';
            doc2.rating = 4.9;
            r.doctors.add(doc2);
            
            // Sample doctor 3
            DoctorInfo doc3 = new DoctorInfo();
            doc3.doctorId = 'SAMPLE003';
            doc3.doctorName = 'Dr. Maria Rodriguez';
            doc3.specialty = req.specialty != null ? req.specialty : 'Radiation Oncology';
            doc3.location = 'Onco Global Cancer Center';
            doc3.availability = 'Next available: Monday 3:30 PM';
            doc3.rating = 4.7;
            r.doctors.add(doc3);
            
            results.add(r);
        }

        return results;
    }

    public class Request {
        @InvocableVariable(
            label='Specialty'
            description='Oncology specialty to filter by'
            required=false
        )
        public String specialty;

        @InvocableVariable(
            label='Condition'
            description='Cancer condition or disease'
            required=false
        )
        public String condition;

        @InvocableVariable(
            label='Location'
            description='Hospital or facility location'
            required=false
        )
        public String location;

        @InvocableVariable(
            label='Department Name'
            description='Department name'
            required=false
        )
        public String departmentName;
    }

    public class Result {
        @InvocableVariable(
            label='Doctors'
            description='List of matching doctors with details'
        )
        public List<DoctorInfo> doctors;

        @InvocableVariable(
            label='Has Results'
            description='Whether any doctors were found'
        )
        public Boolean hasResults;
    }

    public class DoctorInfo {
        @InvocableVariable(label='Doctor ID' description='HealthcareProvider ID')
        public String doctorId;

        @InvocableVariable(label='Doctor Name' description='Provider name')
        public String doctorName;

        @InvocableVariable(label='Specialty' description='Primary specialty')
        public String specialty;

        @InvocableVariable(label='Location' description='Primary facility')
        public String location;

        @InvocableVariable(label='Availability' description='Next available slot')
        public String availability;

        @InvocableVariable(label='Rating' description='Patient ratings')
        public Decimal rating;
    }
}