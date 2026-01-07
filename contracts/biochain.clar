;; BioChain - Blockchain Biofuel Supply Chain Verification System
;; This contract manages the complete lifecycle of biofuel production tracking,
;; from producer registration through batch creation, certification, and distribution.

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-invalid-status (err u104))
(define-constant err-expired-certification (err u105))
(define-constant err-invalid-quantity (err u106))
(define-constant err-invalid-producer (err u107))
(define-constant err-certification-required (err u108))
(define-constant err-invalid-transfer (err u109))
(define-constant err-batch-not-available (err u110))

;; Data Variables
(define-data-var next-producer-id uint u1)
(define-data-var next-batch-id uint u1)
(define-data-var next-cert-id uint u1)
(define-data-var next-transfer-id uint u1)
(define-data-var contract-active bool true)
(define-data-var minimum-quality-score uint u70)

;; Producer Status Types
(define-constant status-pending u1)
(define-constant status-verified u2)
(define-constant status-suspended u3)
(define-constant status-revoked u4)

;; Batch Status Types
(define-constant batch-created u1)
(define-constant batch-in-production u2)
(define-constant batch-quality-tested u3)
(define-constant batch-in-transit u4)
(define-constant batch-delivered u5)
(define-constant batch-rejected u6)

;; Data Maps

;; Producer Registry
(define-map producers
  { producer-id: uint }
  {
    owner: principal,
    name: (string-ascii 100),
    location: (string-ascii 200),
    facility-type: (string-ascii 50),
    production-capacity: uint,
    status: uint,
    registration-block: uint,
    last-updated: uint,
    total-batches: uint,
    verified-by: (optional principal)
  }
)

;; Producer lookup by principal
(define-map producer-lookup
  { owner: principal }
  { producer-id: uint }
)

;; Biofuel Batch Registry
(define-map batches
  { batch-id: uint }
  {
    producer-id: uint,
    feedstock-type: (string-ascii 100),
    quantity-liters: uint,
    production-date: uint,
    status: uint,
    quality-score: uint,
    energy-content: uint,
    emission-rating: uint,
    current-holder: principal,
    certification-id: (optional uint),
    created-block: uint,
    last-updated: uint
  }
)

;; Certification Registry
(define-map certifications
  { cert-id: uint }
  {
    producer-id: uint,
    cert-type: (string-ascii 50),
    issued-by: principal,
    issue-date: uint,
    expiry-date: uint,
    is-valid: bool,
    verification-hash: (string-ascii 64)
  }
)

;; Transfer History
(define-map transfers
  { transfer-id: uint }
  {
    batch-id: uint,
    from-holder: principal,
    to-holder: principal,
    transfer-date: uint,
    location: (string-ascii 200),
    notes: (string-ascii 500)
  }
)

;; Quality Test Records
(define-map quality-tests
  { batch-id: uint, test-number: uint }
  {
    tester: principal,
    test-date: uint,
    quality-score: uint,
    energy-content: uint,
    emission-rating: uint,
    notes: (string-ascii 500)
  }
)

;; Batch quality test counter
(define-map batch-test-count
  { batch-id: uint }
  { count: uint }
)

;; Authorized Verifiers
(define-map verifiers
  { verifier: principal }
  { authorized: bool, added-at: uint }
)

;; Read-only functions

(define-read-only (get-producer (producer-id uint))
  (map-get? producers { producer-id: producer-id })
)

(define-read-only (get-producer-by-principal (owner principal))
  (match (map-get? producer-lookup { owner: owner })
    lookup (map-get? producers { producer-id: (get producer-id lookup) })
    none
  )
)

(define-read-only (get-batch (batch-id uint))
  (map-get? batches { batch-id: batch-id })
)

(define-read-only (get-certification (cert-id uint))
  (map-get? certifications { cert-id: cert-id })
)

(define-read-only (get-transfer (transfer-id uint))
  (map-get? transfers { transfer-id: transfer-id })
)

(define-read-only (get-quality-test (batch-id uint) (test-number uint))
  (map-get? quality-tests { batch-id: batch-id, test-number: test-number })
)

(define-read-only (get-batch-test-count (batch-id uint))
  (default-to u0 (get count (map-get? batch-test-count { batch-id: batch-id })))
)

(define-read-only (is-verifier (verifier principal))
  (default-to false (get authorized (map-get? verifiers { verifier: verifier })))
)

(define-read-only (get-contract-active)
  (var-get contract-active)
)

(define-read-only (get-minimum-quality-score)
  (var-get minimum-quality-score)
)

(define-read-only (get-next-producer-id)
  (var-get next-producer-id)
)

(define-read-only (get-next-batch-id)
  (var-get next-batch-id)
)

;; Private functions

(define-private (is-contract-owner)
  (is-eq tx-sender contract-owner)
)

(define-private (is-producer-owner (producer-id uint))
  (match (map-get? producers { producer-id: producer-id })
    producer (is-eq tx-sender (get owner producer))
    false
  )
)

(define-private (is-batch-holder (batch-id uint))
  (match (map-get? batches { batch-id: batch-id })
    batch (is-eq tx-sender (get current-holder batch))
    false
  )
)

(define-private (is-valid-status (status uint))
  (or (is-eq status status-pending)
      (or (is-eq status status-verified)
          (or (is-eq status status-suspended)
              (is-eq status status-revoked))))
)

(define-private (is-valid-batch-status (status uint))
  (or (is-eq status batch-created)
      (or (is-eq status batch-in-production)
          (or (is-eq status batch-quality-tested)
              (or (is-eq status batch-in-transit)
                  (or (is-eq status batch-delivered)
                      (is-eq status batch-rejected))))))
)

;; Public functions

;; Administrative Functions

(define-public (set-contract-active (active bool))
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (ok (var-set contract-active active))
  )
)

(define-public (set-minimum-quality-score (score uint))
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (asserts! (<= score u100) err-invalid-status)
    (ok (var-set minimum-quality-score score))
  )
)

(define-public (add-verifier (verifier principal))
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (ok (map-set verifiers
      { verifier: verifier }
      { authorized: true, added-at: stacks-block-height }
    ))
  )
)

(define-public (remove-verifier (verifier principal))
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (ok (map-set verifiers
      { verifier: verifier }
      { authorized: false, added-at: stacks-block-height }
    ))
  )
)

;; Producer Functions

(define-public (register-producer
  (name (string-ascii 100))
  (location (string-ascii 200))
  (facility-type (string-ascii 50))
  (production-capacity uint)
)
  (let
    (
      (producer-id (var-get next-producer-id))
    )
    (asserts! (var-get contract-active) err-unauthorized)
    (asserts! (is-none (map-get? producer-lookup { owner: tx-sender })) err-already-exists)
    (asserts! (> production-capacity u0) err-invalid-quantity)
    
    (map-set producers
      { producer-id: producer-id }
      {
        owner: tx-sender,
        name: name,
        location: location,
        facility-type: facility-type,
        production-capacity: production-capacity,
        status: status-pending,
        registration-block: stacks-block-height,
        last-updated: stacks-block-height,
        total-batches: u0,
        verified-by: none
      }
    )
    
    (map-set producer-lookup
      { owner: tx-sender }
      { producer-id: producer-id }
    )
    
    (var-set next-producer-id (+ producer-id u1))
    (ok producer-id)
  )
)

(define-public (update-producer-status (producer-id uint) (new-status uint))
  (let
    (
      (producer (unwrap! (map-get? producers { producer-id: producer-id }) err-not-found))
    )
    (asserts! (is-contract-owner) err-owner-only)
    (asserts! (is-valid-status new-status) err-invalid-status)
    
    (ok (map-set producers
      { producer-id: producer-id }
      (merge producer {
        status: new-status,
        last-updated: stacks-block-height,
        verified-by: (some tx-sender)
      })
    ))
  )
)

(define-public (update-producer-info
  (producer-id uint)
  (location (string-ascii 200))
  (production-capacity uint)
)
  (let
    (
      (producer (unwrap! (map-get? producers { producer-id: producer-id }) err-not-found))
    )
    (asserts! (is-producer-owner producer-id) err-unauthorized)
    (asserts! (> production-capacity u0) err-invalid-quantity)
    
    (ok (map-set producers
      { producer-id: producer-id }
      (merge producer {
        location: location,
        production-capacity: production-capacity,
        last-updated: stacks-block-height
      })
    ))
  )
)

;; Batch Functions

(define-public (create-batch
  (producer-id uint)
  (feedstock-type (string-ascii 100))
  (quantity-liters uint)
  (production-date uint)
)
  (let
    (
      (batch-id (var-get next-batch-id))
      (producer (unwrap! (map-get? producers { producer-id: producer-id }) err-invalid-producer))
    )
    (asserts! (var-get contract-active) err-unauthorized)
    (asserts! (is-producer-owner producer-id) err-unauthorized)
    (asserts! (is-eq (get status producer) status-verified) err-unauthorized)
    (asserts! (> quantity-liters u0) err-invalid-quantity)
    
    (map-set batches
      { batch-id: batch-id }
      {
        producer-id: producer-id,
        feedstock-type: feedstock-type,
        quantity-liters: quantity-liters,
        production-date: production-date,
        status: batch-created,
        quality-score: u0,
        energy-content: u0,
        emission-rating: u0,
        current-holder: tx-sender,
        certification-id: none,
        created-block: stacks-block-height,
        last-updated: stacks-block-height
      }
    )
    
    (map-set producers
      { producer-id: producer-id }
      (merge producer {
        total-batches: (+ (get total-batches producer) u1),
        last-updated: stacks-block-height
      })
    )
    
    (var-set next-batch-id (+ batch-id u1))
    (ok batch-id)
  )
)

(define-public (update-batch-status (batch-id uint) (new-status uint))
  (let
    (
      (batch (unwrap! (map-get? batches { batch-id: batch-id }) err-not-found))
    )
    (asserts! (is-batch-holder batch-id) err-unauthorized)
    (asserts! (is-valid-batch-status new-status) err-invalid-status)
    
    (ok (map-set batches
      { batch-id: batch-id }
      (merge batch {
        status: new-status,
        last-updated: stacks-block-height
      })
    ))
  )
)

(define-public (record-quality-test
  (batch-id uint)
  (quality-score uint)
  (energy-content uint)
  (emission-rating uint)
  (notes (string-ascii 500))
)
  (let
    (
      (batch (unwrap! (map-get? batches { batch-id: batch-id }) err-not-found))
      (test-count (get-batch-test-count batch-id))
      (new-test-number (+ test-count u1))
    )
    (asserts! (is-verifier tx-sender) err-unauthorized)
    (asserts! (<= quality-score u100) err-invalid-status)
    
    (map-set quality-tests
      { batch-id: batch-id, test-number: new-test-number }
      {
        tester: tx-sender,
        test-date: stacks-block-height,
        quality-score: quality-score,
        energy-content: energy-content,
        emission-rating: emission-rating,
        notes: notes
      }
    )
    
    (map-set batch-test-count
      { batch-id: batch-id }
      { count: new-test-number }
    )
    
    (map-set batches
      { batch-id: batch-id }
      (merge batch {
        quality-score: quality-score,
        energy-content: energy-content,
        emission-rating: emission-rating,
        status: batch-quality-tested,
        last-updated: stacks-block-height
      })
    )
    
    (ok new-test-number)
  )
)

(define-public (transfer-batch
  (batch-id uint)
  (to-holder principal)
  (location (string-ascii 200))
  (notes (string-ascii 500))
)
  (let
    (
      (batch (unwrap! (map-get? batches { batch-id: batch-id }) err-not-found))
      (transfer-id (var-get next-transfer-id))
    )
    (asserts! (is-batch-holder batch-id) err-unauthorized)
    (asserts! (not (is-eq tx-sender to-holder)) err-invalid-transfer)
    (asserts! (or (is-eq (get status batch) batch-quality-tested)
                  (is-eq (get status batch) batch-in-transit)) err-batch-not-available)
    
    (map-set transfers
      { transfer-id: transfer-id }
      {
        batch-id: batch-id,
        from-holder: tx-sender,
        to-holder: to-holder,
        transfer-date: stacks-block-height,
        location: location,
        notes: notes
      }
    )
    
    (map-set batches
      { batch-id: batch-id }
      (merge batch {
        current-holder: to-holder,
        status: batch-in-transit,
        last-updated: stacks-block-height
      })
    )
    
    (var-set next-transfer-id (+ transfer-id u1))
    (ok transfer-id)
  )
)

;; Certification Functions

(define-public (issue-certification
  (producer-id uint)
  (cert-type (string-ascii 50))
  (expiry-date uint)
  (verification-hash (string-ascii 64))
)
  (let
    (
      (cert-id (var-get next-cert-id))
      (producer (unwrap! (map-get? producers { producer-id: producer-id }) err-invalid-producer))
    )
    (asserts! (is-verifier tx-sender) err-unauthorized)
    (asserts! (> expiry-date stacks-block-height) err-expired-certification)
    
    (map-set certifications
      { cert-id: cert-id }
      {
        producer-id: producer-id,
        cert-type: cert-type,
        issued-by: tx-sender,
        issue-date: stacks-block-height,
        expiry-date: expiry-date,
        is-valid: true,
        verification-hash: verification-hash
      }
    )
    
    (var-set next-cert-id (+ cert-id u1))
    (ok cert-id)
  )
)

(define-public (revoke-certification (cert-id uint))
  (let
    (
      (cert (unwrap! (map-get? certifications { cert-id: cert-id }) err-not-found))
    )
    (asserts! (or (is-contract-owner) (is-eq tx-sender (get issued-by cert))) err-unauthorized)
    
    (ok (map-set certifications
      { cert-id: cert-id }
      (merge cert { is-valid: false })
    ))
  )
)

(define-public (link-batch-certification (batch-id uint) (cert-id uint))
  (let
    (
      (batch (unwrap! (map-get? batches { batch-id: batch-id }) err-not-found))
      (cert (unwrap! (map-get? certifications { cert-id: cert-id }) err-not-found))
    )
    (asserts! (is-batch-holder batch-id) err-unauthorized)
    (asserts! (is-eq (get producer-id batch) (get producer-id cert)) err-invalid-producer)
    (asserts! (get is-valid cert) err-expired-certification)
    (asserts! (> (get expiry-date cert) stacks-block-height) err-expired-certification)
    
    (ok (map-set batches
      { batch-id: batch-id }
      (merge batch {
        certification-id: (some cert-id),
        last-updated: stacks-block-height
      })
    ))
  )
)

;; title: biochain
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

