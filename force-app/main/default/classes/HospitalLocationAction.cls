/**
 * HospitalLocationAction - Provides hospital location information
 * Wire to Agent Script with: target: "apex://HospitalLocationAction"
 */
public with sharing class HospitalLocationAction {

    @InvocableMethod(
        label='Get Hospital Locations'
        description='Retrieves hospital locations and facility details'
    )
    public static List<Result> execute(List<Request> requests) {
        List<Result> results = new List<Result>();

        for (Request req : requests) {
            Result r = new Result();
            r.locations = new List<LocationInfo>();
            
            // Sample location 1
            LocationInfo loc1 = new LocationInfo();
            loc1.locationId = 'LOC001';
            loc1.locationName = 'Onco Global Main Hospital';
            loc1.address = '123 Medical Center Drive, Mumbai, Maharashtra 400001';
            loc1.phone = '+91 22 1234 5678';
            loc1.servicesOffered = 'Medical Oncology, Surgical Oncology, Radiation Therapy, Chemotherapy';
            loc1.hours = 'Mon-Fri: 8:00 AM - 6:00 PM, Sat: 9:00 AM - 1:00 PM';
            r.locations.add(loc1);
            
            // Sample location 2
            LocationInfo loc2 = new LocationInfo();
            loc2.locationId = 'LOC002';
            loc2.locationName = 'Onco Global Regional Center';
            loc2.address = '456 Healthcare Blvd, Delhi, Delhi 110001';
            loc2.phone = '+91 11 9876 5432';
            loc2.servicesOffered = 'Medical Oncology, Radiation Therapy, Immunotherapy';
            loc2.hours = 'Mon-Sat: 9:00 AM - 5:00 PM';
            r.locations.add(loc2);
            
            // Sample location 3
            LocationInfo loc3 = new LocationInfo();
            loc3.locationId = 'LOC003';
            loc3.locationName = 'Onco Global Cancer Center';
            loc3.address = '789 Wellness Road, Bangalore, Karnataka 560001';
            loc3.phone = '+91 80 2468 1357';
            loc3.servicesOffered = 'Surgical Oncology, Radiation Therapy, Palliative Care';
            loc3.hours = 'Mon-Fri: 7:30 AM - 7:00 PM, Sat-Sun: 9:00 AM - 2:00 PM';
            r.locations.add(loc3);
            
            results.add(r);
        }

        return results;
    }

    public class Request {
        @InvocableVariable(
            label='Service Name'
            description='Specific service to filter locations by'
            required=false
        )
        public String serviceName;
    }

    public class Result {
        @InvocableVariable(
            label='Locations'
            description='List of hospital locations with details'
        )
        public List<LocationInfo> locations;
    }

    public class LocationInfo {
        @InvocableVariable(label='Location ID' description='ServiceTerritory ID')
        public String locationId;

        @InvocableVariable(label='Location Name' description='Hospital name')
        public String locationName;

        @InvocableVariable(label='Address' description='Full address')
        public String address;

        @InvocableVariable(label='Phone' description='Contact number')
        public String phone;

        @InvocableVariable(label='Services Offered' description='Comma-separated services')
        public String servicesOffered;

        @InvocableVariable(label='Hours' description='Operating hours')
        public String hours;
    }
}