# Agent Spec: OncoGlobal_Patient_Scheduling_Agent

## Purpose & Scope

The Onco Global Patient Scheduling Agent serves as an AI-powered Digital Front Door for Onco Global's cancer care network, enabling patients to autonomously discover oncology services, find doctors, and manage their appointment lifecycle (book, reschedule, cancel) across 10+ hospitals without contacting the call center. The agent reduces the 450 daily calls by providing intelligent, conversational self-service for appointment management and care navigation.

## Behavioral Intent

### Core Behaviors
- **Autonomous Reasoning**: Agent decides which topic and action to invoke based on patient intent, not rigid menu navigation
- **Grounded in Salesforce Data**: All responses derive from Health Cloud objects (ServiceAppointment, HealthcareProvider, Account) with zero hallucinations
- **Multi-turn Conversations**: Maintains context across topic switches (remembers patient, doctor preferences, appointment details)
- **Tool Usage**: Calls existing Apex actions (BookAppointmentAction, ManageAppointmentAction, PatientLookupAction) as tools
- **Memory/Context**: Tracks patient identity, selected doctor/department, appointment preferences throughout conversation

### Guardrails
- **Identity Verification**: Must identify patient before booking/managing appointments (security gate pattern)
- **Off-topic Handling**: Redirects non-healthcare queries back to scheduling scope
- **Ambiguity Clarification**: Asks clarifying questions instead of guessing patient intent
- **Escalation**: Provides human handoff for complex medical questions or system failures

### Backing Logic
- **Apex Actions** (existing in org):
  - `BookAppointmentAction` - creates ServiceAppointment records
  - `ManageAppointmentAction` - updates/cancels existing appointments
  - `PatientLookupAction` - finds patient records
  - `OncoAppointmentController` - queries appointment data
- **Flow Actions** (if needed): For reminder scheduling, notification triggers
- **Prompt Templates** (if needed): For care navigation guidance

### State Management
- Patient verification status persists across all topics
- Selected doctor/department/specialty carries forward to booking
- Appointment details (date, time, location) maintained during lifecycle operations

## Topic Map

```mermaid
%%{init: {'theme':'neutral'}}%%
graph TD
    Start[start_agent<br/>patient_front_door]
    
    %% Entry routing
    Start -->|"patient identified"| Discovery[discovery<br/>Topic]
    Start -->|"search doctor"| DoctorSearch[doctor_search<br/>Topic]
    Start -->|"book appointment"| Booking[appointment_booking<br/>Topic]
    Start -->|"manage appointment"| Management[appointment_management<br/>Topic]
    Start -->|"unclear intent"| Ambiguous[ambiguous_question<br/>Topic]
    Start -->|"out of scope"| OffTopic[off_topic<br/>Topic]
    Start -->|"needs human help"| Escalation[escalation<br/>Topic]
    
    %% Discovery flows
    Discovery -->|"found specialty info"| Discovery
    Discovery -->|"want doctor"| DoctorSearch
    Discovery -->|"ready to book"| Booking
    Discovery -->|"back to start"| Start
    
    %% Doctor Search flows
    DoctorSearch -->|"doctor selected"| Booking
    DoctorSearch -->|"need more info"| Discovery
    DoctorSearch -->|"back to start"| Start
    
    %% Booking flows
    Booking -->|"verify patient identity"| IdentityGate[identity_verification<br/>Gate Topic]
    IdentityGate -->|"verified"| Booking
    IdentityGate -->|"failed"| Start
    Booking -->|"appointment created"| BookingConfirmation[booking_confirmation<br/>Topic]
    BookingConfirmation -->|"done"| Start
    
    %% Management flows
    Management -->|"verify patient identity"| IdentityGate
    Management -->|"appointment updated"| ManagementConfirmation[management_confirmation<br/>Topic]
    Management -->|"appointment cancelled"| ManagementConfirmation
    ManagementConfirmation -->|"done"| Start
    
    %% Guardrails
    Ambiguous -->|"clarified"| Start
    OffTopic -->|"redirected"| Start
    Escalation -->|"human handoff"| End[End Session]
```

## Variables

### Patient Context
- `patient_id` (mutable string = "") — Salesforce Account.Id for verified patient. Set by: PatientLookupAction. Read by: All booking/management topics for security gating.
- `patient_name` (mutable string = "") — Patient's full name for confirmation messages. Set by: PatientLookupAction. Read by: Confirmation topics for personalization.
- `patient_phone` (mutable string = "") — Contact phone for appointment reminders. Set by: PatientLookupAction. Read by: Booking topic for ServiceAppointment creation.
- `is_patient_verified` (mutable boolean = False) — Security flag indicating patient identity confirmed. Set by: identity_verification topic. Read by: appointment_booking and appointment_management topics via `available when` gates.

### Doctor/Department Selection
- `selected_doctor_id` (mutable string = "") — HealthcareProvider.Id for chosen doctor. Set by: doctor_search topic via search results. Read by: appointment_booking topic for ServiceAppointment.ProviderId.
- `selected_doctor_name` (mutable string = "") — Doctor's display name for confirmations. Set by: doctor_search action. Read by: booking_confirmation topic.
- `selected_specialty` (mutable string = "") — Oncology specialty (Medical Oncology, Surgical Oncology, Radiation Oncology, Hematology, etc.). Set by: discovery or doctor_search topics. Read by: doctor_search for filtering, booking for ServiceAppointment.AppointmentType.
- `selected_department` (mutable string = "") — Department name when booking by department instead of specific doctor. Set by: discovery topic. Read by: appointment_booking for department-based scheduling.

### Appointment Lifecycle
- `appointment_id` (mutable string = "") — ServiceAppointment.Id for reschedule/cancel operations. Set by: appointment_management lookup. Read by: ManageAppointmentAction.
- `preferred_date` (mutable string = "") — Patient's requested appointment date. Set by: LLM slot-fill from conversation. Read by: BookAppointmentAction.
- `preferred_time` (mutable string = "") — Patient's requested time slot. Set by: LLM slot-fill. Read by: BookAppointmentAction.
- `preferred_location` (mutable string = "") — Hospital/facility name from 10+ locations. Set by: LLM slot-fill or discovery topic. Read by: BookAppointmentAction for ServiceAppointment.ServiceTerritoryId.
- `appointment_action_type` (mutable string = "") — "reschedule" or "cancel" for management operations. Set by: appointment_management topic from user intent. Read by: ManageAppointmentAction to determine operation type.

### Control Flags
- `booking_completed` (mutable boolean = False) — Indicates successful appointment creation. Set by: BookAppointmentAction. Read by: booking_confirmation for transition to completion.
- `management_completed` (mutable boolean = False) — Indicates successful update/cancel. Set by: ManageAppointmentAction. Read by: management_confirmation for transition.
- `has_search_results` (mutable boolean = False) — Internal flag for doctor search results presence. Set by: doctor_search action. Read by: doctor_search topic for result presentation gating.

## Actions & Backing Logic

### lookup_patient (identity_verification, appointment_booking, appointment_management topics)

- **Target:** `apex://PatientLookupAction`
- **Backing Status:** EXISTS (deployed in org)

#### Inputs

| Name | Type | Required | Source |
|------|------|----------|--------|
| patientPhone | string | Yes | LLM slot-fill from conversation (phone number) |
| patientName | string | No | LLM slot-fill for additional verification |
| patientDateOfBirth | date | No | LLM slot-fill for disambiguation |

#### Outputs

| Name | Type | Visible to User? | Source | Notes |
|------|------|-------------------|--------|-------|
| patientId | string | No | Account.Id | Internal - used to set @variables.patient_id |
| patientName | string | Yes | Account.Name | Display for confirmation |
| patientPhone | string | Yes | Account.PersonMobilePhone | Display for confirmation |
| patientEmail | string | Yes | Account.PersonEmail | Display and communication |
| isVerified | boolean | No | Computed | Internal - sets @variables.is_patient_verified |

> **Visibility:** `patientId` and `isVerified` are filtered (`filter_from_agent: True`) as internal routing/gating flags. Name, phone, email are visible for user confirmation.

#### Stubbing Requirement

EXISTS - No stub needed. Existing Apex class in org.

---

### search_doctors (doctor_search topic)

- **Target:** `apex://DoctorSearchAction`
- **Backing Status:** NEEDS STUB

#### Inputs

| Name | Type | Required | Source |
|------|------|----------|--------|
| specialty | string | No | @variables.selected_specialty or LLM slot-fill |
| condition | string | No | LLM slot-fill (e.g., "breast cancer", "leukemia") |
| location | string | No | @variables.preferred_location or LLM slot-fill |
| departmentName | string | No | @variables.selected_department |

#### Outputs

| Name | Type | Visible to User? | Source | Notes |
|------|------|-------------------|--------|-------|
| doctors | list[object] | Yes | HealthcareProvider records | List of matching doctors with details |
| hasResults | boolean | No | Computed | Internal - sets @variables.has_search_results |

**Complex Data Type:** `doctors` requires `complex_data_type_name: "@apexClassType/c__DoctorSearchAction$DoctorInfo"`

**DoctorInfo Structure:**
- `doctorId` (String) - HealthcareProvider.Id
- `doctorName` (String) - HealthcareProvider.Name
- `specialty` (String) - Primary specialty
- `location` (String) - Primary facility
- `availability` (String) - Next available slot summary
- `rating` (Decimal) - Patient ratings if available

> **Visibility:** `doctors` list is visible to present options. `hasResults` is filtered for internal gating.

#### Stubbing Requirement

**NEEDS STUB**: Create invocable Apex class `DoctorSearchAction` with:
- Queries `HealthcareProvider` records with filters
- Joins with `ServiceTerritory` for location filtering
- Returns `DoctorInfo` inner class collection
- Implements bulkified pattern per invocable-apex-template.cls
- Uses `WITH USER_MODE` for field-level security

---

### book_appointment (appointment_booking topic)

- **Target:** `apex://BookAppointmentAction`
- **Backing Status:** EXISTS (deployed in org)

#### Inputs

| Name | Type | Required | Source |
|------|------|----------|--------|
| patientId | string | Yes | @variables.patient_id |
| doctorId | string | No | @variables.selected_doctor_id (if doctor-specific) |
| departmentName | string | No | @variables.selected_department (if department-based) |
| appointmentDate | date | Yes | LLM slot-fill from @variables.preferred_date |
| appointmentTime | string | Yes | LLM slot-fill from @variables.preferred_time |
| location | string | Yes | @variables.preferred_location |
| appointmentType | string | Yes | @variables.selected_specialty or "General Consultation" |
| patientNotes | string | No | LLM slot-fill (reason for visit) |

#### Outputs

| Name | Type | Visible to User? | Source | Notes |
|------|------|-------------------|--------|-------|
| appointmentId | string | Yes | ServiceAppointment.Id | Confirmation number |
| appointmentNumber | string | Yes | ServiceAppointment.AppointmentNumber | Display-friendly ID |
| scheduledStart | datetime | Yes | ServiceAppointment.SchedStartTime | Confirmed date/time |
| providerName | string | Yes | HealthcareProvider.Name | Doctor assigned |
| facilityName | string | Yes | ServiceTerritory.Name | Location confirmed |
| confirmationMessage | string | Yes | Computed | Success message with details |
| isSuccess | boolean | No | Computed | Internal - sets @variables.booking_completed |

> **Visibility:** All details visible except `isSuccess` which gates the confirmation transition.

#### Stubbing Requirement

EXISTS - No stub needed. Existing Apex class in org.

---

### manage_appointment (appointment_management topic)

- **Target:** `apex://ManageAppointmentAction`
- **Backing Status:** EXISTS (deployed in org)

#### Inputs

| Name | Type | Required | Source |
|------|------|----------|--------|
| appointmentId | string | Yes | @variables.appointment_id (from lookup) |
| patientId | string | Yes | @variables.patient_id (for verification) |
| actionType | string | Yes | @variables.appointment_action_type ("reschedule" or "cancel") |
| newDate | date | No | LLM slot-fill (required if reschedule) |
| newTime | string | No | LLM slot-fill (required if reschedule) |
| cancellationReason | string | No | LLM slot-fill (for cancel) |

#### Outputs

| Name | Type | Visible to User? | Source | Notes |
|------|------|-------------------|--------|-------|
| updatedAppointmentId | string | Yes | ServiceAppointment.Id | Same ID, updated record |
| newScheduledStart | datetime | Yes | ServiceAppointment.SchedStartTime | New date/time if rescheduled |
| status | string | Yes | ServiceAppointment.Status | "Scheduled" or "Cancelled" |
| confirmationMessage | string | Yes | Computed | Success message |
| isSuccess | boolean | No | Computed | Internal - sets @variables.management_completed |

> **Visibility:** All details visible except `isSuccess` which gates the confirmation transition.

#### Stubbing Requirement

EXISTS - No stub needed. Existing Apex class in org.

---

### get_specialty_info (discovery topic)

- **Target:** `apex://OncoSpecialtyInfoAction`
- **Backing Status:** NEEDS STUB

#### Inputs

| Name | Type | Required | Source |
|------|------|----------|--------|
| specialtyName | string | No | LLM slot-fill from user query |
| conditionName | string | No | LLM slot-fill (e.g., "lung cancer") |

#### Outputs

| Name | Type | Visible to User? | Source | Notes |
|------|------|-------------------|--------|-------|
| specialtyDescription | string | Yes | Custom metadata or Knowledge articles | What this specialty treats |
| commonConditions | list[string] | Yes | Picklist or Knowledge | Conditions handled |
| availableTreatments | list[string] | Yes | Knowledge articles | Treatment types offered |
| departmentInfo | string | Yes | Custom metadata | Department locations/hours |

> **Visibility:** All fields visible - educational content for patient discovery.

#### Stubbing Requirement

**NEEDS STUB**: Create invocable Apex class `OncoSpecialtyInfoAction` with:
- Queries custom metadata or Knowledge articles about oncology specialties
- Returns structured specialty information
- Fallback to hardcoded specialty descriptions if no Knowledge articles exist
- Could query CareSpecialty or custom Specialty__c object if configured

---

### get_hospital_locations (discovery topic)

- **Target:** `apex://HospitalLocationAction`
- **Backing Status:** NEEDS STUB

#### Inputs

| Name | Type | Required | Source |
|------|------|----------|--------|
| serviceName | string | No | LLM slot-fill (e.g., "radiation therapy") |

#### Outputs

| Name | Type | Visible to User? | Source | Notes |
|------|------|-------------------|--------|-------|
| locations | list[object] | Yes | ServiceTerritory records | Hospital facilities |

**Complex Data Type:** `locations` requires `complex_data_type_name: "@apexClassType/c__HospitalLocationAction$LocationInfo"`

**LocationInfo Structure:**
- `locationId` (String) - ServiceTerritory.Id
- `locationName` (String) - Hospital name
- `address` (String) - Full address
- `phone` (String) - Contact number
- `servicesOffered` (String) - Comma-separated services
- `hours` (String) - Operating hours

> **Visibility:** All location details visible for patient selection.

#### Stubbing Requirement

**NEEDS STUB**: Create invocable Apex class `HospitalLocationAction` with:
- Queries `ServiceTerritory` records representing hospitals/facilities
- Filters by service availability if specified
- Returns `LocationInfo` inner class collection

---

### lookup_appointment (appointment_management topic)

- **Target:** `apex://AppointmentLookupAction`
- **Backing Status:** NEEDS STUB

#### Inputs

| Name | Type | Required | Source |
|------|------|----------|--------|
| patientId | string | Yes | @variables.patient_id |
| appointmentNumber | string | No | LLM slot-fill from user |
| appointmentDate | date | No | LLM slot-fill for disambiguation |

#### Outputs

| Name | Type | Visible to User? | Source | Notes |
|------|------|-------------------|--------|-------|
| appointments | list[object] | Yes | ServiceAppointment records | Patient's upcoming appointments |
| hasAppointments | boolean | No | Computed | Internal - for result gating |

**Complex Data Type:** `appointments` requires `complex_data_type_name: "@apexClassType/c__AppointmentLookupAction$AppointmentInfo"`

**AppointmentInfo Structure:**
- `appointmentId` (String) - ServiceAppointment.Id
- `appointmentNumber` (String) - ServiceAppointment.AppointmentNumber
- `scheduledStart` (Datetime) - ServiceAppointment.SchedStartTime
- `providerName` (String) - Associated HealthcareProvider.Name
- `location` (String) - ServiceTerritory.Name
- `status` (String) - ServiceAppointment.Status

> **Visibility:** `appointments` list visible to display options. `hasAppointments` filtered for internal gating.

#### Stubbing Requirement

**NEEDS STUB**: Create invocable Apex class `AppointmentLookupAction` with:
- Queries `ServiceAppointment` records for given patient
- Filters by appointment number or date if provided
- Returns future/active appointments only (not cancelled/completed)
- Returns `AppointmentInfo` inner class collection

## Gating Logic

### Security Gates (Identity Verification)

**appointment_booking topic - book_appointment action:**
- `available when @variables.is_patient_verified == True`
- **Rationale:** Prevents unauthorized appointment creation. Patient must be verified through identity_verification gate before booking.

**appointment_management topic - manage_appointment action:**
- `available when @variables.is_patient_verified == True and @variables.appointment_id != ""`
- **Rationale:** Requires both patient verification AND appointment lookup completion before allowing reschedule/cancel operations.

### Search Result Gates

**doctor_search topic - transition to booking:**
- `available when @variables.selected_doctor_id != "" or @variables.selected_department != ""`
- **Rationale:** User must select either a specific doctor or department before proceeding to book.

### Completion Gates

**booking_confirmation topic - transition back to start:**
- `available when @variables.booking_completed == True`
- **Rationale:** Only transitions to completion after BookAppointmentAction confirms success.

**management_confirmation topic - transition back to start:**
- `available when @variables.management_completed == True`
- **Rationale:** Only transitions to completion after ManageAppointmentAction confirms success.

### Discovery Flow Gates

**discovery topic - specialty_info action:**
- No gating - always available for educational queries
- **Rationale:** Discovery is open to all users without requiring authentication.

**discovery topic - location_info action:**
- No gating - always available for facility information
- **Rationale:** Hospital locations are public information, no authentication required.

## Architecture Pattern

**Hybrid: Hub-and-Spoke with Verification Gate**

### Primary Pattern: Hub-and-Spoke
- **Hub:** `patient_front_door` (start_agent topic) serves as the intelligent router
- **Spokes:** Four domain topics (discovery, doctor_search, appointment_booking, appointment_management) + three guardrail topics (off_topic, ambiguous_question, escalation)
- **Routing Strategy:** LLM analyzes patient intent and routes to appropriate domain topic. No rigid menu - conversational, intent-based routing.
- **Return Flow:** All domain topics can transition back to hub or directly to related topics (e.g., doctor_search → appointment_booking without returning to hub)

### Secondary Pattern: Verification Gate
- **Gate Topic:** `identity_verification` sits between hub and protected topics (booking, management)
- **Gate Condition:** Collects patient phone/name, calls PatientLookupAction, sets `is_patient_verified` variable
- **Protected Topics:** `appointment_booking` and `appointment_management` use `available when` gates to enforce verification
- **Gate Delegation:** Both booking and management topics delegate to identity_verification when `is_patient_verified == False`, then return to calling topic after verification

### Topic Relationships
1. **Discovery → Doctor Search → Booking:** Natural linear flow for new patients exploring care options
2. **Hub → Management:** Direct path for existing patients with appointment numbers
3. **Any Topic → Guardrails:** Off-topic, ambiguity, and escalation accessible from any domain topic
4. **Booking/Management → Identity Gate → Back:** Verification gate enforces security without disrupting conversation flow

### Transition Types
- **Handoffs:** Hub to domain topics, confirmation topics to hub (one-way, conversation context reset)
- **Delegations:** Protected topics to identity_verification (intent to return, explicit return transition coded)

## Agent Configuration

- **developer_name:** `OncoGlobal_Patient_Scheduling_Agent`
- **agent_label:** `Onco Global Patient Scheduling`
- **agent_type:** `AgentforceServiceAgent`
  - **Reasoning:** Customer-facing agent accessible via web and WhatsApp channels. Patients are external users, not Salesforce employees. Requires MessagingSession integration for multi-channel support. Must run as Einstein Agent User with appropriate data access permissions.
- **default_agent_user:** **REQUIRED** - Must be queried from org
  - **Query:** `SELECT Username FROM User WHERE Profile.UserLicense.Name = 'Einstein Agent' AND IsActive = true LIMIT 5`
  - **Permissions Required:** See [Agent User Setup & Permissions](agent-user-setup.md)
    - Read: Account, ServiceAppointment, HealthcareProvider, ServiceTerritory
    - Create/Update: ServiceAppointment
    - Execute: All Apex actions (BookAppointmentAction, ManageAppointmentAction, PatientLookupAction, etc.)

### Multi-Channel Configuration
- **Web Channel:** Einstein Messaging for Web embedded on Onco Global website
- **WhatsApp Channel:** Messaging for WhatsApp integrated via Salesforce Messaging
- **Connection:** Requires `connection messaging:` block in agent config with MessagingSession linked variables
- **Session Persistence:** Patient context (patient_id, selected_doctor, preferences) persists across multi-turn conversations within same session

### Environment Prerequisites Checklist
- [ ] Einstein Agent User exists in org (query completed)
- [ ] Einstein Agent User has Read access to: Account, ServiceAppointment, HealthcareProvider, ServiceTerritory
- [ ] Einstein Agent User has Create/Update access to: ServiceAppointment
- [ ] Einstein Agent User has Execute permission on all Apex actions
- [ ] Permission set assigned to Einstein Agent User includes all required object/action permissions
- [ ] MessagingSession object accessible for multi-channel support
- [ ] Existing Apex actions validated: BookAppointmentAction, ManageAppointmentAction, PatientLookupAction
- [ ] Stub Apex actions created: DoctorSearchAction, OncoSpecialtyInfoAction, HospitalLocationAction, AppointmentLookupAction

## Implementation Summary

### Existing Actions (3)
1. **PatientLookupAction** - EXISTS
2. **BookAppointmentAction** - EXISTS  
3. **ManageAppointmentAction** - EXISTS

### Required Stubs (4)
1. **DoctorSearchAction** - NEEDS STUB (searches HealthcareProvider by specialty/condition/location)
2. **OncoSpecialtyInfoAction** - NEEDS STUB (provides oncology specialty education)
3. **HospitalLocationAction** - NEEDS STUB (queries ServiceTerritory for hospital locations)
4. **AppointmentLookupAction** - NEEDS STUB (finds patient's appointments for management)

### Topics (11)
1. **patient_front_door** (start_agent) - Hub router
2. **discovery** - Oncology service/specialty exploration
3. **doctor_search** - Find doctors by specialty/condition
4. **appointment_booking** - Create new appointments
5. **appointment_management** - Reschedule/cancel appointments
6. **identity_verification** - Security gate for patient authentication
7. **booking_confirmation** - Success message for new appointments
8. **management_confirmation** - Success message for updated/cancelled appointments
9. **off_topic** - Redirect non-healthcare queries
10. **ambiguous_question** - Clarification requests
11. **escalation** - Human handoff via @utils.escalate

### Key Agentforce-First Features
✅ **Autonomous Reasoning** - LLM-driven topic routing, no rigid menus
✅ **Tool Usage** - 7 Apex actions as tools (3 existing + 4 stubs)
✅ **Grounded Data** - All responses from Health Cloud objects
✅ **Multi-turn Memory** - Variables persist patient context across topics
✅ **Multi-channel** - Service agent supports web + WhatsApp
✅ **Security Gates** - Identity verification before protected operations
✅ **Conversational** - Natural language understanding, not button clicks

---

**Next Steps:**
1. Get user approval for this Agent Spec
2. Verify Einstein Agent User exists in org
3. Generate authoring bundle
4. Write Agent Script code implementing all 11 topics
5. Create 4 stub Apex actions
6. Validate and preview with live actions
7. Publish and activate agent
8. Configure multi-channel access (web + WhatsApp)
