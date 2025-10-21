;; EmergencyResponseCoordination - Incident Reporter Contract
;; Emergency response coordination platform connecting first responders, hospitals, and emergency services

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u1000))
(define-constant ERR_INVALID_INCIDENT (err u1001))
(define-constant ERR_INCIDENT_NOT_FOUND (err u1002))
(define-constant ERR_INVALID_PRIORITY (err u1003))
(define-constant ERR_RESOURCE_NOT_FOUND (err u1004))
(define-constant ERR_INVALID_STATUS (err u1005))
(define-constant ERR_AGENCY_NOT_FOUND (err u1006))
(define-constant ERR_INVALID_RESPONSE (err u1007))
(define-constant ERR_INCIDENT_CLOSED (err u1008))

;; Priority levels (1 = critical, 5 = routine)
(define-constant PRIORITY_CRITICAL u1)
(define-constant PRIORITY_HIGH u2)
(define-constant PRIORITY_MEDIUM u3)
(define-constant PRIORITY_LOW u4)
(define-constant PRIORITY_ROUTINE u5)

;; Incident status codes
(define-constant STATUS_REPORTED u1)
(define-constant STATUS_DISPATCHED u2)
(define-constant STATUS_EN_ROUTE u3)
(define-constant STATUS_ON_SCENE u4)
(define-constant STATUS_RESOLVED u5)
(define-constant STATUS_CLOSED u6)

;; Response types
(define-constant RESPONSE_POLICE u1)
(define-constant RESPONSE_FIRE u2)
(define-constant RESPONSE_EMS u3)
(define-constant RESPONSE_HOSPITAL u4)
(define-constant RESPONSE_MULTI u5)

;; Data Maps and Variables

;; Emergency agencies registry
(define-map emergency-agencies
  { agency-id: uint }
  {
    name: (string-ascii 100),
    agency-type: uint,
    location: (string-ascii 200),
    contact: (string-ascii 50),
    capacity: uint,
    available-units: uint,
    active: bool
  }
)

;; Incident records
(define-map incident-records
  { incident-id: uint }
  {
    reporter: principal,
    incident-type: (string-ascii 100),
    location: (string-ascii 200),
    description: (string-ascii 500),
    priority: uint,
    status: uint,
    timestamp: uint,
    response-time: uint,
    resolution-time: uint,
    assigned-agencies: (list 10 uint),
    estimated-resources: uint
  }
)

;; Resource deployments
(define-map resource-deployments
  { deployment-id: uint }
  {
    incident-id: uint,
    agency-id: uint,
    resource-type: (string-ascii 50),
    units-deployed: uint,
    deployment-time: uint,
    arrival-time: uint,
    status: uint
  }
)

;; Response performance metrics
(define-map response-metrics
  { metric-id: uint }
  {
    incident-id: uint,
    agency-id: uint,
    response-time: uint,
    resolution-time: uint,
    resource-efficiency: uint,
    outcome-rating: uint
  }
)

;; Inter-agency coordination requests
(define-map coordination-requests
  { request-id: uint }
  {
    requesting-agency: uint,
    target-agency: uint,
    incident-id: uint,
    resource-requested: (string-ascii 100),
    urgency: uint,
    status: uint,
    timestamp: uint
  }
)

;; Global counters
(define-data-var next-agency-id uint u1)
(define-data-var next-incident-id uint u1)
(define-data-var next-deployment-id uint u1)
(define-data-var next-metric-id uint u1)
(define-data-var next-request-id uint u1)
(define-data-var total-incidents uint u0)
(define-data-var total-responses uint u0)

;; Private Functions

;; Calculate priority based on incident type and description
(define-private (calculate-incident-priority (incident-type (string-ascii 100)))
  (if (or (is-eq incident-type "cardiac-arrest") 
          (is-eq incident-type "major-fire") 
          (is-eq incident-type "mass-casualty"))
      PRIORITY_CRITICAL
      (if (or (is-eq incident-type "vehicle-accident") 
              (is-eq incident-type "assault") 
              (is-eq incident-type "building-fire"))
          PRIORITY_HIGH
          (if (or (is-eq incident-type "medical-emergency") 
                  (is-eq incident-type "domestic-dispute"))
              PRIORITY_MEDIUM
              PRIORITY_LOW
          )
      )
  )
)

;; Determine required resources based on incident priority and type
(define-private (calculate-required-resources (priority uint) (incident-type (string-ascii 100)))
  (if (is-eq priority PRIORITY_CRITICAL)
      u5  ;; High resource allocation for critical incidents
      (if (is-eq priority PRIORITY_HIGH)
          u3  ;; Medium resource allocation
          u1  ;; Standard resource allocation
      )
  )
)

;; Calculate response time score (lower is better)
(define-private (calculate-response-score (response-time uint) (priority uint))
  (if (is-eq priority PRIORITY_CRITICAL)
      (if (<= response-time u5) u100 u50)  ;; 5 blocks for critical
      (if (is-eq priority PRIORITY_HIGH)
          (if (<= response-time u10) u100 u75)  ;; 10 blocks for high
          (if (<= response-time u20) u100 u80)   ;; 20 blocks for others
      )
  )
)

;; Update agency availability after deployment
(define-private (update-agency-capacity (agency-id uint) (units-deployed uint))
  (let ((agency-data (unwrap! (map-get? emergency-agencies { agency-id: agency-id }) false)))
    (if (>= (get available-units agency-data) units-deployed)
        (begin
          (map-set emergency-agencies { agency-id: agency-id }
            {
              name: (get name agency-data),
              agency-type: (get agency-type agency-data),
              location: (get location agency-data),
              contact: (get contact agency-data),
              capacity: (get capacity agency-data),
              available-units: (- (get available-units agency-data) units-deployed),
              active: (get active agency-data)
            }
          )
          true
        )
        false
    )
  )
)

;; Public Functions

;; Register emergency agency
(define-public (register-agency (name (string-ascii 100)) (agency-type uint) (location (string-ascii 200)) (contact (string-ascii 50)) (capacity uint))
  (let ((agency-id (var-get next-agency-id)))
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (and (> capacity u0) (<= agency-type u5)) ERR_INVALID_INCIDENT)
    
    (map-set emergency-agencies { agency-id: agency-id }
      {
        name: name,
        agency-type: agency-type,
        location: location,
        contact: contact,
        capacity: capacity,
        available-units: capacity,
        active: true
      }
    )
    
    (var-set next-agency-id (+ agency-id u1))
    (ok agency-id)
  )
)

;; Report new emergency incident
(define-public (report-incident (incident-type (string-ascii 100)) (location (string-ascii 200)) (description (string-ascii 500)))
  (let ((incident-id (var-get next-incident-id))
        (priority (calculate-incident-priority incident-type))
        (required-resources (calculate-required-resources priority incident-type)))
    
    (asserts! (> (len incident-type) u0) ERR_INVALID_INCIDENT)
    (asserts! (> (len location) u0) ERR_INVALID_INCIDENT)
    
    (map-set incident-records { incident-id: incident-id }
      {
        reporter: tx-sender,
        incident-type: incident-type,
        location: location,
        description: description,
        priority: priority,
        status: STATUS_REPORTED,
        timestamp: stacks-block-height,
        response-time: u0,
        resolution-time: u0,
        assigned-agencies: (list),
        estimated-resources: required-resources
      }
    )
    
    (var-set next-incident-id (+ incident-id u1))
    (var-set total-incidents (+ (var-get total-incidents) u1))
    
    (ok {
      incident-id: incident-id,
      priority: priority,
      estimated-resources: required-resources,
      status: STATUS_REPORTED
    })
  )
)

;; Deploy resources to incident
(define-public (deploy-resources (incident-id uint) (agency-id uint) (resource-type (string-ascii 50)) (units uint))
  (let ((incident-data (unwrap! (map-get? incident-records { incident-id: incident-id }) ERR_INCIDENT_NOT_FOUND))
        (agency-data (unwrap! (map-get? emergency-agencies { agency-id: agency-id }) ERR_AGENCY_NOT_FOUND))
        (deployment-id (var-get next-deployment-id)))
    
    (asserts! (not (is-eq (get status incident-data) STATUS_CLOSED)) ERR_INCIDENT_CLOSED)
    (asserts! (get active agency-data) ERR_AGENCY_NOT_FOUND)
    (asserts! (>= (get available-units agency-data) units) ERR_INVALID_RESPONSE)
    
    ;; Update agency availability
    (asserts! (update-agency-capacity agency-id units) ERR_INVALID_RESPONSE)
    
    ;; Record deployment
    (map-set resource-deployments { deployment-id: deployment-id }
      {
        incident-id: incident-id,
        agency-id: agency-id,
        resource-type: resource-type,
        units-deployed: units,
        deployment-time: stacks-block-height,
        arrival-time: u0,
        status: STATUS_DISPATCHED
      }
    )
    
    ;; Update incident status
    (map-set incident-records { incident-id: incident-id }
      {
        reporter: (get reporter incident-data),
        incident-type: (get incident-type incident-data),
        location: (get location incident-data),
        description: (get description incident-data),
        priority: (get priority incident-data),
        status: STATUS_DISPATCHED,
        timestamp: (get timestamp incident-data),
        response-time: (- stacks-block-height (get timestamp incident-data)),
        resolution-time: (get resolution-time incident-data),
        assigned-agencies: (unwrap-panic (as-max-len? (append (get assigned-agencies incident-data) agency-id) u10)),
        estimated-resources: (get estimated-resources incident-data)
      }
    )
    
    (var-set next-deployment-id (+ deployment-id u1))
    (var-set total-responses (+ (var-get total-responses) u1))
    
    (ok {
      deployment-id: deployment-id,
      estimated-arrival: (+ stacks-block-height u5),
      units-deployed: units
    })
  )
)

;; Update incident status
(define-public (update-incident-status (incident-id uint) (new-status uint))
  (let ((incident-data (unwrap! (map-get? incident-records { incident-id: incident-id }) ERR_INCIDENT_NOT_FOUND)))
    (asserts! (or (is-eq tx-sender (get reporter incident-data)) (is-eq tx-sender CONTRACT_OWNER)) ERR_UNAUTHORIZED)
    (asserts! (and (>= new-status STATUS_REPORTED) (<= new-status STATUS_CLOSED)) ERR_INVALID_STATUS)
    
    (map-set incident-records { incident-id: incident-id }
      {
        reporter: (get reporter incident-data),
        incident-type: (get incident-type incident-data),
        location: (get location incident-data),
        description: (get description incident-data),
        priority: (get priority incident-data),
        status: new-status,
        timestamp: (get timestamp incident-data),
        response-time: (get response-time incident-data),
        resolution-time: (if (is-eq new-status STATUS_RESOLVED) 
                            (- stacks-block-height (get timestamp incident-data)) 
                            (get resolution-time incident-data)),
        assigned-agencies: (get assigned-agencies incident-data),
        estimated-resources: (get estimated-resources incident-data)
      }
    )
    
    (ok new-status)
  )
)

;; Create inter-agency coordination request
(define-public (request-coordination (requesting-agency uint) (target-agency uint) (incident-id uint) (resource-requested (string-ascii 100)) (urgency uint))
  (let ((request-id (var-get next-request-id)))
    (asserts! (is-some (map-get? emergency-agencies { agency-id: requesting-agency })) ERR_AGENCY_NOT_FOUND)
    (asserts! (is-some (map-get? emergency-agencies { agency-id: target-agency })) ERR_AGENCY_NOT_FOUND)
    (asserts! (is-some (map-get? incident-records { incident-id: incident-id })) ERR_INCIDENT_NOT_FOUND)
    (asserts! (and (>= urgency u1) (<= urgency u5)) ERR_INVALID_PRIORITY)
    
    (map-set coordination-requests { request-id: request-id }
      {
        requesting-agency: requesting-agency,
        target-agency: target-agency,
        incident-id: incident-id,
        resource-requested: resource-requested,
        urgency: urgency,
        status: STATUS_REPORTED,
        timestamp: stacks-block-height
      }
    )
    
    (var-set next-request-id (+ request-id u1))
    
    (ok {
      request-id: request-id,
      status: STATUS_REPORTED,
      estimated-response: (+ stacks-block-height u3)
    })
  )
)

;; Record performance metrics
(define-public (record-performance (incident-id uint) (agency-id uint) (outcome-rating uint))
  (let ((incident-data (unwrap! (map-get? incident-records { incident-id: incident-id }) ERR_INCIDENT_NOT_FOUND))
        (metric-id (var-get next-metric-id)))
    
    (asserts! (is-some (map-get? emergency-agencies { agency-id: agency-id })) ERR_AGENCY_NOT_FOUND)
    (asserts! (and (>= outcome-rating u1) (<= outcome-rating u100)) ERR_INVALID_RESPONSE)
    
    (map-set response-metrics { metric-id: metric-id }
      {
        incident-id: incident-id,
        agency-id: agency-id,
        response-time: (get response-time incident-data),
        resolution-time: (get resolution-time incident-data),
        resource-efficiency: (calculate-response-score (get response-time incident-data) (get priority incident-data)),
        outcome-rating: outcome-rating
      }
    )
    
    (var-set next-metric-id (+ metric-id u1))
    (ok metric-id)
  )
)

;; Read-only functions

;; Get incident details
(define-read-only (get-incident (incident-id uint))
  (map-get? incident-records { incident-id: incident-id })
)

;; Get agency information
(define-read-only (get-agency (agency-id uint))
  (map-get? emergency-agencies { agency-id: agency-id })
)

;; Get deployment details
(define-read-only (get-deployment (deployment-id uint))
  (map-get? resource-deployments { deployment-id: deployment-id })
)

;; Get performance metrics
(define-read-only (get-metrics (metric-id uint))
  (map-get? response-metrics { metric-id: metric-id })
)

;; Get coordination request
(define-read-only (get-coordination-request (request-id uint))
  (map-get? coordination-requests { request-id: request-id })
)

;; Get system statistics
(define-read-only (get-system-stats)
  {
    total-incidents: (var-get total-incidents),
    total-responses: (var-get total-responses),
    active-agencies: (- (var-get next-agency-id) u1),
    next-incident-id: (var-get next-incident-id)
  }
)

;; Get agency capacity status
(define-read-only (get-agency-availability (agency-id uint))
  (match (map-get? emergency-agencies { agency-id: agency-id })
    agency-data
      (some {
        available-units: (get available-units agency-data),
        total-capacity: (get capacity agency-data),
        utilization: (if (> (get capacity agency-data) u0)
                        (/ (* (- (get capacity agency-data) (get available-units agency-data)) u100) 
                           (get capacity agency-data))
                        u0),
        active: (get active agency-data)
      })
    none
  )
)

