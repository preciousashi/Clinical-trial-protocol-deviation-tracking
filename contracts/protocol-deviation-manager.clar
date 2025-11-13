;; Protocol Deviation Manager Contract
;; Manages clinical trial protocol deviations, impact assessment, sponsor reporting, and corrective actions

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-severity (err u103))
(define-constant err-already-exists (err u104))
(define-constant err-invalid-status (err u105))
(define-constant err-invalid-impact (err u106))

;; Data Variables
(define-data-var deviation-counter uint u0)
(define-data-var corrective-action-counter uint u0)
(define-data-var report-counter uint u0)

;; Data Maps

;; Protocol Deviation Storage
(define-map protocol-deviations
  { deviation-id: uint }
  {
    protocol-id: (string-ascii 50),
    subject-id: (string-ascii 50),
    deviation-type: (string-ascii 100),
    description: (string-utf8 500),
    severity: (string-ascii 20),
    date-occurred: uint,
    date-identified: uint,
    reported-by: principal,
    site-id: (string-ascii 50),
    status: (string-ascii 20),
    subject-impact: (string-ascii 20),
    data-impact: bool
  }
)

;; Impact Assessment Storage
(define-map impact-assessments
  { deviation-id: uint }
  {
    assessed-by: principal,
    assessment-date: uint,
    subject-safety-impact: (string-ascii 20),
    data-integrity-impact: (string-ascii 20),
    protocol-compliance-impact: (string-ascii 20),
    assessment-notes: (string-utf8 500),
    requires-irb-report: bool,
    requires-sponsor-report: bool,
    immediate-action-required: bool
  }
)

;; Sponsor Report Storage
(define-map sponsor-reports
  { report-id: uint }
  {
    deviation-id: uint,
    sponsor-id: (string-ascii 50),
    report-date: uint,
    reported-by: principal,
    report-type: (string-ascii 30),
    acknowledgment-date: uint,
    acknowledgment-received: bool,
    follow-up-required: bool
  }
)

;; Corrective Action Plans
(define-map corrective-actions
  { action-id: uint }
  {
    deviation-id: uint,
    action-description: (string-utf8 500),
    preventive-measures: (string-utf8 500),
    responsible-party: principal,
    target-completion-date: uint,
    actual-completion-date: uint,
    status: (string-ascii 20),
    effectiveness-verified: bool,
    verification-date: uint,
    verification-notes: (string-utf8 300)
  }
)

;; Authorized Personnel
(define-map authorized-personnel
  { user: principal }
  { 
    role: (string-ascii 30),
    site-id: (string-ascii 50),
    authorized: bool,
    authorization-date: uint
  }
)

;; Read-only functions

(define-read-only (get-deviation (deviation-id uint))
  (map-get? protocol-deviations { deviation-id: deviation-id })
)

(define-read-only (get-impact-assessment (deviation-id uint))
  (map-get? impact-assessments { deviation-id: deviation-id })
)

(define-read-only (get-sponsor-report (report-id uint))
  (map-get? sponsor-reports { report-id: report-id })
)

(define-read-only (get-corrective-action (action-id uint))
  (map-get? corrective-actions { action-id: action-id })
)

(define-read-only (get-personnel-authorization (user principal))
  (map-get? authorized-personnel { user: user })
)

(define-read-only (get-deviation-counter)
  (ok (var-get deviation-counter))
)

(define-read-only (get-corrective-action-counter)
  (ok (var-get corrective-action-counter))
)

(define-read-only (get-report-counter)
  (ok (var-get report-counter))
)

(define-read-only (is-authorized (user principal))
  (match (map-get? authorized-personnel { user: user })
    personnel (get authorized personnel)
    false
  )
)

;; Private functions

(define-private (is-valid-severity (severity (string-ascii 20)))
  (or (is-eq severity "minor")
      (or (is-eq severity "major")
          (is-eq severity "critical")))
)

(define-private (is-valid-status (status (string-ascii 20)))
  (or (is-eq status "open")
      (or (is-eq status "under-review")
          (or (is-eq status "resolved")
              (is-eq status "closed"))))
)

(define-private (is-valid-impact (impact (string-ascii 20)))
  (or (is-eq impact "none")
      (or (is-eq impact "minimal")
          (or (is-eq impact "moderate")
              (is-eq impact "significant"))))
)

;; Public functions

;; Authorize personnel
(define-public (authorize-personnel (user principal) (role (string-ascii 30)) (site-id (string-ascii 50)))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set authorized-personnel
      { user: user }
      {
        role: role,
        site-id: site-id,
        authorized: true,
        authorization-date: block-height
      }
    ))
  )
)

;; Revoke personnel authorization
(define-public (revoke-authorization (user principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set authorized-personnel
      { user: user }
      {
        role: "",
        site-id: "",
        authorized: false,
        authorization-date: block-height
      }
    ))
  )
)

;; Document protocol deviation
(define-public (document-deviation
  (protocol-id (string-ascii 50))
  (subject-id (string-ascii 50))
  (deviation-type (string-ascii 100))
  (description (string-utf8 500))
  (severity (string-ascii 20))
  (date-occurred uint)
  (site-id (string-ascii 50))
  (subject-impact (string-ascii 20))
  (data-impact bool))
  (let
    (
      (new-deviation-id (+ (var-get deviation-counter) u1))
    )
    (asserts! (is-authorized tx-sender) err-unauthorized)
    (asserts! (is-valid-severity severity) err-invalid-severity)
    (asserts! (is-valid-impact subject-impact) err-invalid-impact)
    (map-set protocol-deviations
      { deviation-id: new-deviation-id }
      {
        protocol-id: protocol-id,
        subject-id: subject-id,
        deviation-type: deviation-type,
        description: description,
        severity: severity,
        date-occurred: date-occurred,
        date-identified: block-height,
        reported-by: tx-sender,
        site-id: site-id,
        status: "open",
        subject-impact: subject-impact,
        data-impact: data-impact
      }
    )
    (var-set deviation-counter new-deviation-id)
    (ok new-deviation-id)
  )
)

;; Conduct impact assessment
(define-public (conduct-impact-assessment
  (deviation-id uint)
  (subject-safety-impact (string-ascii 20))
  (data-integrity-impact (string-ascii 20))
  (protocol-compliance-impact (string-ascii 20))
  (assessment-notes (string-utf8 500))
  (requires-irb-report bool)
  (requires-sponsor-report bool)
  (immediate-action-required bool))
  (begin
    (asserts! (is-authorized tx-sender) err-unauthorized)
    (asserts! (is-some (map-get? protocol-deviations { deviation-id: deviation-id })) err-not-found)
    (asserts! (is-valid-impact subject-safety-impact) err-invalid-impact)
    (asserts! (is-valid-impact data-integrity-impact) err-invalid-impact)
    (asserts! (is-valid-impact protocol-compliance-impact) err-invalid-impact)
    (ok (map-set impact-assessments
      { deviation-id: deviation-id }
      {
        assessed-by: tx-sender,
        assessment-date: block-height,
        subject-safety-impact: subject-safety-impact,
        data-integrity-impact: data-integrity-impact,
        protocol-compliance-impact: protocol-compliance-impact,
        assessment-notes: assessment-notes,
        requires-irb-report: requires-irb-report,
        requires-sponsor-report: requires-sponsor-report,
        immediate-action-required: immediate-action-required
      }
    ))
  )
)

;; Submit sponsor report
(define-public (submit-sponsor-report
  (deviation-id uint)
  (sponsor-id (string-ascii 50))
  (report-type (string-ascii 30)))
  (let
    (
      (new-report-id (+ (var-get report-counter) u1))
    )
    (asserts! (is-authorized tx-sender) err-unauthorized)
    (asserts! (is-some (map-get? protocol-deviations { deviation-id: deviation-id })) err-not-found)
    (map-set sponsor-reports
      { report-id: new-report-id }
      {
        deviation-id: deviation-id,
        sponsor-id: sponsor-id,
        report-date: block-height,
        reported-by: tx-sender,
        report-type: report-type,
        acknowledgment-date: u0,
        acknowledgment-received: false,
        follow-up-required: false
      }
    )
    (var-set report-counter new-report-id)
    (ok new-report-id)
  )
)

;; Acknowledge sponsor report
(define-public (acknowledge-sponsor-report (report-id uint) (follow-up-required bool))
  (begin
    (asserts! (is-authorized tx-sender) err-unauthorized)
    (asserts! (is-some (map-get? sponsor-reports { report-id: report-id })) err-not-found)
    (match (map-get? sponsor-reports { report-id: report-id })
      report
      (ok (map-set sponsor-reports
        { report-id: report-id }
        (merge report {
          acknowledgment-date: block-height,
          acknowledgment-received: true,
          follow-up-required: follow-up-required
        })
      ))
      err-not-found
    )
  )
)

;; Create corrective action plan
(define-public (create-corrective-action
  (deviation-id uint)
  (action-description (string-utf8 500))
  (preventive-measures (string-utf8 500))
  (responsible-party principal)
  (target-completion-date uint))
  (let
    (
      (new-action-id (+ (var-get corrective-action-counter) u1))
    )
    (asserts! (is-authorized tx-sender) err-unauthorized)
    (asserts! (is-some (map-get? protocol-deviations { deviation-id: deviation-id })) err-not-found)
    (map-set corrective-actions
      { action-id: new-action-id }
      {
        deviation-id: deviation-id,
        action-description: action-description,
        preventive-measures: preventive-measures,
        responsible-party: responsible-party,
        target-completion-date: target-completion-date,
        actual-completion-date: u0,
        status: "planned",
        effectiveness-verified: false,
        verification-date: u0,
        verification-notes: u""
      }
    )
    (var-set corrective-action-counter new-action-id)
    (ok new-action-id)
  )
)

;; Complete corrective action
(define-public (complete-corrective-action (action-id uint))
  (begin
    (asserts! (is-authorized tx-sender) err-unauthorized)
    (asserts! (is-some (map-get? corrective-actions { action-id: action-id })) err-not-found)
    (match (map-get? corrective-actions { action-id: action-id })
      action
      (ok (map-set corrective-actions
        { action-id: action-id }
        (merge action {
          actual-completion-date: block-height,
          status: "completed"
        })
      ))
      err-not-found
    )
  )
)

;; Verify corrective action effectiveness
(define-public (verify-action-effectiveness
  (action-id uint)
  (verification-notes (string-utf8 300)))
  (begin
    (asserts! (is-authorized tx-sender) err-unauthorized)
    (asserts! (is-some (map-get? corrective-actions { action-id: action-id })) err-not-found)
    (match (map-get? corrective-actions { action-id: action-id })
      action
      (ok (map-set corrective-actions
        { action-id: action-id }
        (merge action {
          effectiveness-verified: true,
          verification-date: block-height,
          verification-notes: verification-notes,
          status: "verified"
        })
      ))
      err-not-found
    )
  )
)

;; Update deviation status
(define-public (update-deviation-status (deviation-id uint) (new-status (string-ascii 20)))
  (begin
    (asserts! (is-authorized tx-sender) err-unauthorized)
    (asserts! (is-valid-status new-status) err-invalid-status)
    (asserts! (is-some (map-get? protocol-deviations { deviation-id: deviation-id })) err-not-found)
    (match (map-get? protocol-deviations { deviation-id: deviation-id })
      deviation
      (ok (map-set protocol-deviations
        { deviation-id: deviation-id }
        (merge deviation { status: new-status })
      ))
      err-not-found
    )
  )
)


;; title: protocol-deviation-manager
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

