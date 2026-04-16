/**
 * PatientLookupAction
 *
 * Agentforce tool: verifies and retrieves a patient identity from Salesforce
 * using either a phone number or a name + date-of-birth combination.
 *
 * The agent MUST call this action first before any appointment operation
 * to establish the patient's contactId and accountId.
 */
public with sharing class PatientLookupAction {

    // ─── Input ────────────────────────────────────────────────────────────────

    public class Request {
        @InvocableVariable(
            label='Phone Number'
            description='Patient phone number (with or without country code). Preferred lookup key.'
            required=false
        )
        public String phone;

        @InvocableVariable(
            label='Patient Full Name'
            description='Full name of the patient, used together with dateOfBirth when phone is unavailable.'
            required=false
        )
        public String name;

        @InvocableVariable(
            label='Date of Birth'
            description='Patient date of birth in YYYY-MM-DD format. Used together with name when phone is unavailable.'
            required=false
        )
        public String dateOfBirth;
    }

    // ─── Output ───────────────────────────────────────────────────────────────

    public class Result {
        @InvocableVariable(label='Found' description='True if a matching patient record was found.')
        public Boolean found;

        @InvocableVariable(label='Patient Account Id' description='Salesforce Id of the patient Account (Person Account).')
        public String patientAccountId;

        @InvocableVariable(label='Patient Contact Id' description='Salesforce Id of the underlying Contact record (used for ServiceAppointment.ContactId).')
        public String contactId;

        @InvocableVariable(label='Patient Name' description='Full name of the patient as stored in Salesforce.')
        public String patientName;

        @InvocableVariable(label='Phone' description='Phone number on record.')
        public String phone;

        @InvocableVariable(label='Error Message' description='Describes the problem when found=false.')
        public String errorMessage;
    }

    // ─── Action ───────────────────────────────────────────────────────────────

    @InvocableMethod(
        label='Look Up Patient'
        description='Finds a patient in Salesforce using their phone number, or their name + date of birth. Returns the patient Account Id and Contact Id needed for appointment booking. Always call this first before booking, rescheduling, or cancelling.'
        category='Onco Global — Patient'
    )
    public static List<Result> lookupPatient(List<Request> requests) {
        List<Result> results = new List<Result>();

        for (Request req : requests) {
            results.add(findPatient(req));
        }

        return results;
    }

    // ─── Private helpers ──────────────────────────────────────────────────────

    private static Result findPatient(Request req) {
        Result res = new Result();

        // Validate: at least phone OR (name + dob) must be provided
        Boolean hasPhone = String.isNotBlank(req.phone);
        Boolean hasNameAndDob = String.isNotBlank(req.name) && String.isNotBlank(req.dateOfBirth);

        if (!hasPhone && !hasNameAndDob) {
            res.found = false;
            res.errorMessage = 'Please provide either a phone number, or both your full name and date of birth.';
            return res;
        }

        List<Account> patients;

        if (hasPhone) {
            // Normalise phone: strip spaces and dashes for flexible matching
            String normPhone = req.phone.replaceAll('[\\s\\-\\(\\)]', '');
            patients = [
                SELECT Id, Name, Phone, PersonContactId, PersonBirthdate
                FROM Account
                WHERE IsPersonAccount = TRUE
                  AND (Phone = :req.phone OR Phone = :normPhone)
                LIMIT 2
            ];
        } else {
            Date dob;
            try {
                dob = Date.valueOf(req.dateOfBirth);
            } catch (Exception e) {
                res.found = false;
                res.errorMessage = 'Date of birth format is invalid. Please use YYYY-MM-DD (e.g. 1985-04-22).';
                return res;
            }

            patients = [
                SELECT Id, Name, Phone, PersonContactId, PersonBirthdate
                FROM Account
                WHERE IsPersonAccount = TRUE
                  AND Name = :req.name
                  AND PersonBirthdate = :dob
                LIMIT 2
            ];
        }

        if (patients.isEmpty()) {
            res.found = false;
            res.errorMessage = 'No patient record found with the details provided. Please verify your phone number or name and date of birth.';
            return res;
        }

        if (patients.size() > 1) {
            res.found = false;
            res.errorMessage = 'Multiple records match these details. Please provide your phone number so we can identify you precisely.';
            return res;
        }

        Account patient = patients[0];
        res.found = true;
        res.patientAccountId = patient.Id;
        res.contactId = patient.PersonContactId;
        res.patientName = patient.Name;
        res.phone = patient.Phone;
        return res;
    }
}