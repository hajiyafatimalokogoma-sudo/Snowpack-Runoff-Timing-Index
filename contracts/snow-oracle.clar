;; title: snow-oracle
;; version: 1.0.0
;; summary: SWE from SNOTEL + satellite retrievals
;; description: Aggregates and validates snow water equivalent (SWE) data from multiple sources
;;              including SNOTEL ground stations and satellite retrievals for hydropower hedging

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-INVALID-SOURCE (err u101))
(define-constant ERR-INVALID-DATA (err u102))
(define-constant ERR-SOURCE-EXISTS (err u103))
(define-constant ERR-SOURCE-NOT-FOUND (err u104))
(define-constant ERR-STALE-DATA (err u105))
(define-constant ERR-QUALITY-THRESHOLD (err u106))

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant MAX-SWE-VALUE u10000) ;; Maximum SWE in millimeters
(define-constant MIN-QUALITY-SCORE u70) ;; Minimum quality score (0-100)
(define-constant MAX-DATA-AGE u144) ;; Maximum age in blocks (~24 hours)

;; Data variables
(define-data-var total-sources uint u0)
(define-data-var total-measurements uint u0)
(define-data-var contract-active bool true)

;; Data source registry
(define-map data-sources
  { source-id: uint }
  {
    name: (string-ascii 50),
    source-type: (string-ascii 20),
    is-active: bool,
    reliability-score: uint,
    last-updated: uint,
    total-submissions: uint
  }
)

;; SWE measurements storage
(define-map swe-measurements
  { source-id: uint, timestamp: uint }
  {
    swe-value: uint,
    elevation: uint,
    latitude: int,
    longitude: int,
    quality-score: uint,
    block-height: uint,
    submitter: principal
  }
)

;; Latest measurement per source
(define-map latest-measurements
  { source-id: uint }
  {
    swe-value: uint,
    timestamp: uint,
    quality-score: uint,
    block-height: uint
  }
)

;; Authorized data providers
(define-map authorized-providers
  { provider: principal }
  { is-authorized: bool }
)

;; Public functions

;; Register a new data source
(define-public (register-data-source (name (string-ascii 50)) (source-type (string-ascii 20)))
  (let
    (
      (new-source-id (+ (var-get total-sources) u1))
    )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (is-none (map-get? data-sources { source-id: new-source-id })) ERR-SOURCE-EXISTS)
    
    (map-set data-sources
      { source-id: new-source-id }
      {
        name: name,
        source-type: source-type,
        is-active: true,
        reliability-score: u100,
        last-updated: block-height,
        total-submissions: u0
      }
    )
    (var-set total-sources new-source-id)
    (ok new-source-id)
  )
)

;; Submit SWE measurement
(define-public (submit-measurement 
    (source-id uint)
    (swe-value uint)
    (elevation uint)
    (latitude int)
    (longitude int)
    (quality-score uint)
    (timestamp uint))
  (let
    (
      (source (unwrap! (map-get? data-sources { source-id: source-id }) ERR-SOURCE-NOT-FOUND))
      (is-provider (default-to false (get is-authorized (map-get? authorized-providers { provider: tx-sender }))))
    )
    (asserts! (or (is-eq tx-sender CONTRACT-OWNER) is-provider) ERR-NOT-AUTHORIZED)
    (asserts! (get is-active source) ERR-INVALID-SOURCE)
    (asserts! (var-get contract-active) ERR-NOT-AUTHORIZED)
    (asserts! (<= swe-value MAX-SWE-VALUE) ERR-INVALID-DATA)
    (asserts! (>= quality-score MIN-QUALITY-SCORE) ERR-QUALITY-THRESHOLD)
    
    ;; Store measurement
    (map-set swe-measurements
      { source-id: source-id, timestamp: timestamp }
      {
        swe-value: swe-value,
        elevation: elevation,
        latitude: latitude,
        longitude: longitude,
        quality-score: quality-score,
        block-height: block-height,
        submitter: tx-sender
      }
    )
    
    ;; Update latest measurement
    (map-set latest-measurements
      { source-id: source-id }
      {
        swe-value: swe-value,
        timestamp: timestamp,
        quality-score: quality-score,
        block-height: block-height
      }
    )
    
    ;; Update source metadata
    (map-set data-sources
      { source-id: source-id }
      (merge source {
        last-updated: block-height,
        total-submissions: (+ (get total-submissions source) u1)
      })
    )
    
    (var-set total-measurements (+ (var-get total-measurements) u1))
    (ok true)
  )
)

;; Authorize a data provider
(define-public (authorize-provider (provider principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (map-set authorized-providers { provider: provider } { is-authorized: true })
    (ok true)
  )
)

;; Revoke provider authorization
(define-public (revoke-provider (provider principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (map-set authorized-providers { provider: provider } { is-authorized: false })
    (ok true)
  )
)

;; Update source active status
(define-public (set-source-status (source-id uint) (active bool))
  (let
    (
      (source (unwrap! (map-get? data-sources { source-id: source-id }) ERR-SOURCE-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (map-set data-sources
      { source-id: source-id }
      (merge source { is-active: active })
    )
    (ok true)
  )
)

;; Toggle contract active status
(define-public (toggle-contract-status)
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (var-set contract-active (not (var-get contract-active)))
    (ok (var-get contract-active))
  )
)

;; Read-only functions

;; Get data source information
(define-read-only (get-data-source (source-id uint))
  (map-get? data-sources { source-id: source-id })
)

;; Get specific measurement
(define-read-only (get-measurement (source-id uint) (timestamp uint))
  (map-get? swe-measurements { source-id: source-id, timestamp: timestamp })
)

;; Get latest measurement for a source
(define-read-only (get-latest-measurement (source-id uint))
  (map-get? latest-measurements { source-id: source-id })
)

;; Check if provider is authorized
(define-read-only (is-provider-authorized (provider principal))
  (default-to false (get is-authorized (map-get? authorized-providers { provider: provider })))
)

;; Get total number of sources
(define-read-only (get-total-sources)
  (ok (var-get total-sources))
)

;; Get total number of measurements
(define-read-only (get-total-measurements)
  (ok (var-get total-measurements))
)

;; Check if contract is active
(define-read-only (is-contract-active)
  (ok (var-get contract-active))
)

;; Validate measurement freshness
(define-read-only (is-measurement-fresh (source-id uint))
  (match (map-get? latest-measurements { source-id: source-id })
    measurement
      (ok (<= (- block-height (get block-height measurement)) MAX-DATA-AGE))
    (ok false)
  )
)

;; Get contract owner
(define-read-only (get-contract-owner)
  (ok CONTRACT-OWNER)
)
