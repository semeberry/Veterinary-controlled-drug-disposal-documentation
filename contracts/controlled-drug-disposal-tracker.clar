;; Controlled Drug Disposal Tracker
;; Document drug waste, coordinate witness verification, maintain disposal logs, ensure DEA compliance, and prevent diversion

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-invalid-input (err u103))
(define-constant err-unauthorized (err u104))
(define-constant err-not-verified (err u105))
(define-constant err-already-verified (err u106))
(define-constant err-invalid-quantity (err u107))

;; DEA Schedule levels
(define-constant schedule-ii u2)
(define-constant schedule-iii u3)
(define-constant schedule-iv u4)
(define-constant schedule-v u5)

;; Disposal status
(define-constant status-pending u1)
(define-constant status-witnessed u2)
(define-constant status-approved u3)
(define-constant status-completed u4)
(define-constant status-flagged u5)

;; Data Variables
(define-data-var disposal-record-counter uint u0)
(define-data-var witness-verification-counter uint u0)
(define-data-var compliance-event-counter uint u0)

;; Data Maps

;; Disposal Records
(define-map disposal-records
  { disposal-id: uint }
  {
    drug-name: (string-ascii 100),
    dea-schedule: uint,
    quantity-disposed: uint,
    unit: (string-ascii 20),
    disposal-reason: (string-ascii 200),
    disposal-method: (string-ascii 100),
    disposal-date: uint,
    initiated-by: principal,
    status: uint,
    witness-count: uint,
    approved: bool,
    created-at: uint,
    notes: (string-ascii 500)
  }
)

;; Witness Verifications
(define-map witness-verifications
  { verification-id: uint }
  {
    disposal-id: uint,
    witness: principal,
    witness-name: (string-ascii 100),
    credentials: (string-ascii 100),
    verification-date: uint,
    verified: bool,
    signature-hash: (string-ascii 64),
    comments: (string-ascii 300)
  }
)

;; Compliance Events
(define-map compliance-events
  { event-id: uint }
  {
    disposal-id: uint,
    event-type: (string-ascii 100),
    event-description: (string-ascii 300),
    event-date: uint,
    reported-by: principal,
    severity: (string-ascii 50),
    resolved: bool
  }
)

;; Inventory Links
(define-map inventory-links
  { disposal-id: uint }
  {
    inventory-id: uint,
    original-quantity: uint,
    disposed-quantity: uint,
    remaining-balance: uint,
    reconciled: bool,
    reconciliation-date: uint
  }
)

;; Authorized Veterinarians
(define-map authorized-veterinarians
  { veterinarian: principal }
  { authorized: bool, license-number: (string-ascii 50) }
)

;; Authorized Witnesses
(define-map authorized-witnesses
  { witness: principal }
  { authorized: bool, credentials: (string-ascii 100) }
)

;; Disposal to Witness mapping
(define-map disposal-witnesses
  { disposal-id: uint, witness: principal }
  { verified: bool }
)

;; Read-only functions

(define-read-only (get-disposal-record (disposal-id uint))
  (map-get? disposal-records { disposal-id: disposal-id })
)

(define-read-only (get-witness-verification (verification-id uint))
  (map-get? witness-verifications { verification-id: verification-id })
)

(define-read-only (get-compliance-event (event-id uint))
  (map-get? compliance-events { event-id: event-id })
)

(define-read-only (get-inventory-link (disposal-id uint))
  (map-get? inventory-links { disposal-id: disposal-id })
)

(define-read-only (get-disposal-record-count)
  (var-get disposal-record-counter)
)

(define-read-only (get-witness-verification-count)
  (var-get witness-verification-counter)
)

(define-read-only (get-compliance-event-count)
  (var-get compliance-event-counter)
)

(define-read-only (is-veterinarian-authorized (vet principal))
  (default-to false (get authorized (map-get? authorized-veterinarians { veterinarian: vet })))
)

(define-read-only (is-witness-authorized (witness principal))
  (default-to false (get authorized (map-get? authorized-witnesses { witness: witness })))
)

(define-read-only (has-witness-verified (disposal-id uint) (witness principal))
  (default-to false (get verified (map-get? disposal-witnesses { disposal-id: disposal-id, witness: witness })))
)

;; Private functions

(define-private (is-contract-owner)
  (is-eq tx-sender contract-owner)
)

(define-private (validate-dea-schedule (schedule uint))
  (or
    (is-eq schedule schedule-ii)
    (is-eq schedule schedule-iii)
    (is-eq schedule schedule-iv)
    (is-eq schedule schedule-v)
  )
)

(define-private (validate-status (status uint))
  (or
    (is-eq status status-pending)
    (is-eq status status-witnessed)
    (is-eq status status-approved)
    (is-eq status status-completed)
    (is-eq status status-flagged)
  )
)

;; Public functions

;; Authorize veterinarian
(define-public (authorize-veterinarian (vet principal) (license-number (string-ascii 50)))
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (asserts! (> (len license-number) u0) err-invalid-input)
    
    (map-set authorized-veterinarians
      { veterinarian: vet }
      { authorized: true, license-number: license-number }
    )
    (ok true)
  )
)

;; Authorize witness
(define-public (authorize-witness (witness principal) (credentials (string-ascii 100)))
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (asserts! (> (len credentials) u0) err-invalid-input)
    
    (map-set authorized-witnesses
      { witness: witness }
      { authorized: true, credentials: credentials }
    )
    (ok true)
  )
)

;; Create disposal record
(define-public (create-disposal-record
  (drug-name (string-ascii 100))
  (dea-schedule uint)
  (quantity-disposed uint)
  (unit (string-ascii 20))
  (disposal-reason (string-ascii 200))
  (disposal-method (string-ascii 100))
)
  (let
    (
      (new-disposal-id (+ (var-get disposal-record-counter) u1))
      (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
    )
    (asserts! (is-veterinarian-authorized tx-sender) err-unauthorized)
    (asserts! (> (len drug-name) u0) err-invalid-input)
    (asserts! (validate-dea-schedule dea-schedule) err-invalid-input)
    (asserts! (> quantity-disposed u0) err-invalid-quantity)
    
    (map-set disposal-records
      { disposal-id: new-disposal-id }
      {
        drug-name: drug-name,
        dea-schedule: dea-schedule,
        quantity-disposed: quantity-disposed,
        unit: unit,
        disposal-reason: disposal-reason,
        disposal-method: disposal-method,
        disposal-date: current-time,
        initiated-by: tx-sender,
        status: status-pending,
        witness-count: u0,
        approved: false,
        created-at: current-time,
        notes: ""
      }
    )
    
    (var-set disposal-record-counter new-disposal-id)
    (ok new-disposal-id)
  )
)

;; Add witness verification
(define-public (add-witness-verification
  (disposal-id uint)
  (witness-name (string-ascii 100))
  (signature-hash (string-ascii 64))
  (comments (string-ascii 300))
)
  (let
    (
      (new-verification-id (+ (var-get witness-verification-counter) u1))
      (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
      (disposal-record (unwrap! (map-get? disposal-records { disposal-id: disposal-id }) err-not-found))
      (witness-creds (unwrap! (map-get? authorized-witnesses { witness: tx-sender }) err-unauthorized))
    )
    (asserts! (get authorized witness-creds) err-unauthorized)
    (asserts! (not (has-witness-verified disposal-id tx-sender)) err-already-verified)
    (asserts! (> (len witness-name) u0) err-invalid-input)
    
    (map-set witness-verifications
      { verification-id: new-verification-id }
      {
        disposal-id: disposal-id,
        witness: tx-sender,
        witness-name: witness-name,
        credentials: (get credentials witness-creds),
        verification-date: current-time,
        verified: true,
        signature-hash: signature-hash,
        comments: comments
      }
    )
    
    ;; Mark witness as having verified this disposal
    (map-set disposal-witnesses
      { disposal-id: disposal-id, witness: tx-sender }
      { verified: true }
    )
    
    ;; Update disposal record witness count
    (map-set disposal-records
      { disposal-id: disposal-id }
      (merge disposal-record {
        witness-count: (+ (get witness-count disposal-record) u1),
        status: status-witnessed
      })
    )
    
    (var-set witness-verification-counter new-verification-id)
    (ok new-verification-id)
  )
)

;; Approve disposal (requires minimum 2 witnesses)
(define-public (approve-disposal (disposal-id uint))
  (let
    (
      (disposal-record (unwrap! (map-get? disposal-records { disposal-id: disposal-id }) err-not-found))
    )
    (asserts! (or (is-contract-owner) (is-veterinarian-authorized tx-sender)) err-unauthorized)
    (asserts! (>= (get witness-count disposal-record) u2) err-not-verified)
    (asserts! (is-eq (get status disposal-record) status-witnessed) err-not-verified)
    
    (map-set disposal-records
      { disposal-id: disposal-id }
      (merge disposal-record {
        status: status-approved,
        approved: true
      })
    )
    (ok true)
  )
)

;; Update disposal status
(define-public (update-disposal-status (disposal-id uint) (new-status uint))
  (let
    (
      (disposal-record (unwrap! (map-get? disposal-records { disposal-id: disposal-id }) err-not-found))
    )
    (asserts! (or (is-contract-owner) (is-veterinarian-authorized tx-sender)) err-unauthorized)
    (asserts! (validate-status new-status) err-invalid-input)
    
    (map-set disposal-records
      { disposal-id: disposal-id }
      (merge disposal-record { status: new-status })
    )
    (ok true)
  )
)

;; Add disposal notes
(define-public (add-disposal-notes (disposal-id uint) (notes (string-ascii 500)))
  (let
    (
      (disposal-record (unwrap! (map-get? disposal-records { disposal-id: disposal-id }) err-not-found))
    )
    (asserts! (or (is-contract-owner) (is-veterinarian-authorized tx-sender)) err-unauthorized)
    
    (map-set disposal-records
      { disposal-id: disposal-id }
      (merge disposal-record { notes: notes })
    )
    (ok true)
  )
)

;; Record compliance event
(define-public (record-compliance-event
  (disposal-id uint)
  (event-type (string-ascii 100))
  (event-description (string-ascii 300))
  (severity (string-ascii 50))
)
  (let
    (
      (new-event-id (+ (var-get compliance-event-counter) u1))
      (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
      (disposal-record (unwrap! (map-get? disposal-records { disposal-id: disposal-id }) err-not-found))
    )
    (asserts! (or (is-contract-owner) (is-veterinarian-authorized tx-sender)) err-unauthorized)
    (asserts! (> (len event-type) u0) err-invalid-input)
    
    (map-set compliance-events
      { event-id: new-event-id }
      {
        disposal-id: disposal-id,
        event-type: event-type,
        event-description: event-description,
        event-date: current-time,
        reported-by: tx-sender,
        severity: severity,
        resolved: false
      }
    )
    
    (var-set compliance-event-counter new-event-id)
    (ok new-event-id)
  )
)

;; Update compliance event status
(define-public (update-compliance-status (event-id uint) (resolved bool))
  (let
    (
      (compliance-event (unwrap! (map-get? compliance-events { event-id: event-id }) err-not-found))
    )
    (asserts! (is-contract-owner) err-owner-only)
    
    (map-set compliance-events
      { event-id: event-id }
      (merge compliance-event { resolved: resolved })
    )
    (ok true)
  )
)

;; Flag discrepancy
(define-public (flag-discrepancy (disposal-id uint) (description (string-ascii 300)))
  (let
    (
      (disposal-record (unwrap! (map-get? disposal-records { disposal-id: disposal-id }) err-not-found))
      (new-event-id (+ (var-get compliance-event-counter) u1))
      (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
    )
    (asserts! (or (is-contract-owner) (is-veterinarian-authorized tx-sender)) err-unauthorized)
    
    ;; Update disposal status to flagged
    (map-set disposal-records
      { disposal-id: disposal-id }
      (merge disposal-record { status: status-flagged })
    )
    
    ;; Create compliance event
    (map-set compliance-events
      { event-id: new-event-id }
      {
        disposal-id: disposal-id,
        event-type: "Discrepancy Flagged",
        event-description: description,
        event-date: current-time,
        reported-by: tx-sender,
        severity: "High",
        resolved: false
      }
    )
    
    (var-set compliance-event-counter new-event-id)
    (ok new-event-id)
  )
)

;; Link disposal to inventory
(define-public (link-to-inventory
  (disposal-id uint)
  (inventory-id uint)
  (original-quantity uint)
)
  (let
    (
      (disposal-record (unwrap! (map-get? disposal-records { disposal-id: disposal-id }) err-not-found))
      (disposed-qty (get quantity-disposed disposal-record))
    )
    (asserts! (or (is-contract-owner) (is-veterinarian-authorized tx-sender)) err-unauthorized)
    (asserts! (>= original-quantity disposed-qty) err-invalid-quantity)
    
    (map-set inventory-links
      { disposal-id: disposal-id }
      {
        inventory-id: inventory-id,
        original-quantity: original-quantity,
        disposed-quantity: disposed-qty,
        remaining-balance: (- original-quantity disposed-qty),
        reconciled: false,
        reconciliation-date: u0
      }
    )
    (ok true)
  )
)

;; Reconcile quantities
(define-public (reconcile-quantities (disposal-id uint))
  (let
    (
      (inventory-link (unwrap! (map-get? inventory-links { disposal-id: disposal-id }) err-not-found))
      (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
    )
    (asserts! (or (is-contract-owner) (is-veterinarian-authorized tx-sender)) err-unauthorized)
    
    (map-set inventory-links
      { disposal-id: disposal-id }
      (merge inventory-link {
        reconciled: true,
        reconciliation-date: current-time
      })
    )
    (ok true)
  )
)

;; Update remaining balance
(define-public (update-remaining-balance (disposal-id uint) (new-balance uint))
  (let
    (
      (inventory-link (unwrap! (map-get? inventory-links { disposal-id: disposal-id }) err-not-found))
    )
    (asserts! (is-contract-owner) err-owner-only)
    
    (map-set inventory-links
      { disposal-id: disposal-id }
      (merge inventory-link { remaining-balance: new-balance })
    )
    (ok true)
  )
)

;; Revoke veterinarian authorization
(define-public (revoke-veterinarian (vet principal))
  (let
    (
      (vet-record (unwrap! (map-get? authorized-veterinarians { veterinarian: vet }) err-not-found))
    )
    (asserts! (is-contract-owner) err-owner-only)
    
    (map-set authorized-veterinarians
      { veterinarian: vet }
      (merge vet-record { authorized: false })
    )
    (ok true)
  )
)

;; Revoke witness authorization
(define-public (revoke-witness (witness principal))
  (let
    (
      (witness-record (unwrap! (map-get? authorized-witnesses { witness: witness }) err-not-found))
    )
    (asserts! (is-contract-owner) err-owner-only)
    
    (map-set authorized-witnesses
      { witness: witness }
      (merge witness-record { authorized: false })
    )
    (ok true)
  )
)


;; title: controlled-drug-disposal-tracker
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

