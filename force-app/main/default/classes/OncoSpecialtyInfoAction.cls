/**
 * OncoSpecialtyInfoAction - Provides oncology specialty information
 * Wire to Agent Script with: target: "apex://OncoSpecialtyInfoAction"
 */
public with sharing class OncoSpecialtyInfoAction {

    @InvocableMethod(
        label='Get Specialty Info'
        description='Retrieves oncology specialty information and common conditions'
    )
    public static List<Result> execute(List<Request> requests) {
        List<Result> results = new List<Result>();

        for (Request req : requests) {
            Result r = new Result();
            
            // Return sample specialty information
            r.specialtyDescription = 'Our oncology specialists provide comprehensive cancer care using the latest treatment approaches and technologies.';
            
            r.commonConditions = new List<String>{
                'Breast Cancer',
                'Lung Cancer',
                'Colorectal Cancer',
                'Prostate Cancer',
                'Leukemia',
                'Lymphoma'
            };
            
            r.availableTreatments = new List<String>{
                'Chemotherapy',
                'Radiation Therapy',
                'Surgical Oncology',
                'Immunotherapy',
                'Targeted Therapy',
                'Hormone Therapy'
            };
            
            r.departmentInfo = 'We have oncology departments across all 10+ Onco Global hospitals. Call center hours: Mon-Fri 8AM-6PM, Sat 9AM-1PM.';
            
            results.add(r);
        }

        return results;
    }

    public class Request {
        @InvocableVariable(
            label='Specialty Name'
            description='Name of oncology specialty'
            required=false
        )
        public String specialtyName;

        @InvocableVariable(
            label='Condition Name'
            description='Cancer condition or disease name'
            required=false
        )
        public String conditionName;
    }

    public class Result {
        @InvocableVariable(
            label='Specialty Description'
            description='Description of the specialty'
        )
        public String specialtyDescription;

        @InvocableVariable(
            label='Common Conditions'
            description='List of common conditions treated'
        )
        public List<String> commonConditions;

        @InvocableVariable(
            label='Available Treatments'
            description='Available treatment types'
        )
        public List<String> availableTreatments;

        @InvocableVariable(
            label='Department Info'
            description='Department locations and hours'
        )
        public String departmentInfo;
    }
}