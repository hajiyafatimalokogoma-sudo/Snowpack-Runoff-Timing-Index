;; title: hydro-payouts
;; version: 1.0.0
;; summary: Payout when runoff arrives too early/late relative to demand
;; description: Executes conditional payouts based on melt timing anomalies for hydropower
;;              hedge participants with transparent calculation methodology

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u300))
(define-constant ERR-INVALID-POSITION (err u301))
(define-constant ERR-INSUFFICIENT-COLLATERAL (err u302))
(define-constant ERR-POSITION-CLOSED (err u303))
(define-constant ERR-ALREADY-SETTLED (err u304))
(define-constant ERR-INVALID-AMOUNT (err u305))
(define-constant ERR-TRANSFER-FAILED (err u306))
(define-constant ERR-NO-ANOMALY (err u307))

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant MIN-POSITION-SIZE u1000000) ;; 1 STX in micro-STX
(define-constant MAX-POSITION-SIZE u100000000000) ;; 100,000 STX
(define-constant PAYOUT-MULTIPLIER u100) ;; Base multiplier for payouts
(define-constant EARLY-RUNOFF-TYPE u1)
(define-constant LATE-RUNOFF-TYPE u2)
(define-constant MIN-ANOMALY-DAYS u7)

;; Data variables
(define-data-var total-positions uint u0)
(define-data-var total-volume-locked uint u0)
(define-data-var total-payouts uint u0)
(define-data-var contract-active bool true)

;; Position registry
(define-map positions
  { position-id: uint }
  {
    holder: principal,
    basin-id: uint,
    year: uint,
    position-type: uint,
    collateral-amount: uint,
    strike-days: uint,
    is-settled: bool,
    payout-amount: uint,
    opened-at: uint,
    settled-at: uint
  }
)

;; User positions tracking
(define-map user-positions
  { holder: principal, position-id: uint }
  { exists: bool }
)

;; Basin payout parameters
(define-map payout-parameters
  { basin-id: uint }
  {
    payout-rate: uint,
    max-payout-ratio: uint,
    min-trigger-days: uint,
    is-active: bool
  }
)

;; Settlement records
(define-map settlements
  { position-id: uint }
  {
    anomaly-days: int,
    payout-calculated: uint,
    settlement-block: uint,
    settled-by: principal
  }
)

;; Collateral pool
(define-map collateral-pool
  { basin-id: uint, year: uint }
  {
    total-early-collateral: uint,
    total-late-collateral: uint,
    total-positions: uint
  }
)

;; Public functions

;; Open a hedge position
(define-public (open-position
    (basin-id uint)
    (year uint)
    (position-type uint)
    (collateral-amount uint)
    (strike-days uint))
  (let
    (
      (new-position-id (+ (var-get total-positions) u1))
      (params (unwrap! (map-get? payout-parameters { basin-id: basin-id }) ERR-INVALID-POSITION))
    )
    (asserts! (var-get contract-active) ERR-NOT-AUTHORIZED)
    (asserts! (get is-active params) ERR-INVALID-POSITION)
    (asserts! (>= collateral-amount MIN-POSITION-SIZE) ERR-INVALID-AMOUNT)
    (asserts! (<= collateral-amount MAX-POSITION-SIZE) ERR-INVALID-AMOUNT)
    (asserts! (or (is-eq position-type EARLY-RUNOFF-TYPE) 
                  (is-eq position-type LATE-RUNOFF-TYPE)) ERR-INVALID-POSITION)
    
    ;; Transfer collateral to contract
    (unwrap! (stx-transfer? collateral-amount tx-sender (as-contract tx-sender)) ERR-TRANSFER-FAILED)
    
    ;; Create position
    (map-set positions
      { position-id: new-position-id }
      {
        holder: tx-sender,
        basin-id: basin-id,
        year: year,
        position-type: position-type,
        collateral-amount: collateral-amount,
        strike-days: strike-days,
        is-settled: false,
        payout-amount: u0,
        opened-at: block-height,
        settled-at: u0
      }
    )
    
    ;; Track user position
    (map-set user-positions
      { holder: tx-sender, position-id: new-position-id }
      { exists: true }
    )
    
    ;; Update collateral pool
    (let
      (
        (pool (default-to 
                { total-early-collateral: u0, total-late-collateral: u0, total-positions: u0 }
                (map-get? collateral-pool { basin-id: basin-id, year: year })))
      )
      (map-set collateral-pool
        { basin-id: basin-id, year: year }
        {
          total-early-collateral: (if (is-eq position-type EARLY-RUNOFF-TYPE)
                                     (+ (get total-early-collateral pool) collateral-amount)
                                     (get total-early-collateral pool)),
          total-late-collateral: (if (is-eq position-type LATE-RUNOFF-TYPE)
                                    (+ (get total-late-collateral pool) collateral-amount)
                                    (get total-late-collateral pool)),
          total-positions: (+ (get total-positions pool) u1)
        }
      )
    )
    
    (var-set total-positions new-position-id)
    (var-set total-volume-locked (+ (var-get total-volume-locked) collateral-amount))
    (ok new-position-id)
  )
)

;; Settle a position based on anomaly data
(define-public (settle-position (position-id uint) (anomaly-days int))
  (let
    (
      (position (unwrap! (map-get? positions { position-id: position-id }) ERR-INVALID-POSITION))
      (params (unwrap! (map-get? payout-parameters { basin-id: (get basin-id position) }) ERR-INVALID-POSITION))
      (anomaly-abs (if (< anomaly-days 0) (* anomaly-days -1) anomaly-days))
    )
    (asserts! (not (get is-settled position)) ERR-ALREADY-SETTLED)
    (asserts! (>= (to-uint anomaly-abs) (get strike-days position)) ERR-NO-ANOMALY)
    
    ;; Check position type matches anomaly direction
    (asserts! 
      (or 
        (and (is-eq (get position-type position) EARLY-RUNOFF-TYPE) (< anomaly-days 0))
        (and (is-eq (get position-type position) LATE-RUNOFF-TYPE) (> anomaly-days 0))
      )
      ERR-NO-ANOMALY
    )
    
    ;; Calculate payout
    (let
      (
        (days-over-strike (- (to-uint anomaly-abs) (get strike-days position)))
        (payout-amount (/ (* (get collateral-amount position) 
                            (get payout-rate params) 
                            days-over-strike) 
                         u1000))
        (max-payout (/ (* (get collateral-amount position) (get max-payout-ratio params)) u100))
        (final-payout (if (> payout-amount max-payout) max-payout payout-amount))
      )
      
      ;; Transfer payout to holder
      (unwrap! (as-contract (stx-transfer? final-payout tx-sender (get holder position))) ERR-TRANSFER-FAILED)
      
      ;; Update position
      (map-set positions
        { position-id: position-id }
        (merge position {
          is-settled: true,
          payout-amount: final-payout,
          settled-at: block-height
        })
      )
      
      ;; Record settlement
      (map-set settlements
        { position-id: position-id }
        {
          anomaly-days: anomaly-days,
          payout-calculated: final-payout,
          settlement-block: block-height,
          settled-by: tx-sender
        }
      )
      
      (var-set total-payouts (+ (var-get total-payouts) final-payout))
      (ok final-payout)
    )
  )
)

;; Set payout parameters for a basin
(define-public (set-payout-parameters
    (basin-id uint)
    (payout-rate uint)
    (max-payout-ratio uint)
    (min-trigger-days uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (map-set payout-parameters
      { basin-id: basin-id }
      {
        payout-rate: payout-rate,
        max-payout-ratio: max-payout-ratio,
        min-trigger-days: min-trigger-days,
        is-active: true
      }
    )
    (ok true)
  )
)

;; Close position without settlement (before anomaly determination)
(define-public (close-position (position-id uint))
  (let
    (
      (position (unwrap! (map-get? positions { position-id: position-id }) ERR-INVALID-POSITION))
    )
    (asserts! (is-eq tx-sender (get holder position)) ERR-NOT-AUTHORIZED)
    (asserts! (not (get is-settled position)) ERR-POSITION-CLOSED)
    
    ;; Return collateral
    (unwrap! (as-contract (stx-transfer? (get collateral-amount position) tx-sender (get holder position))) ERR-TRANSFER-FAILED)
    
    (map-set positions
      { position-id: position-id }
      (merge position {
        is-settled: true,
        settled-at: block-height
      })
    )
    (ok true)
  )
)

;; Toggle contract status
(define-public (toggle-contract-status)
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (var-set contract-active (not (var-get contract-active)))
    (ok (var-get contract-active))
  )
)

;; Read-only functions

;; Get position details
(define-read-only (get-position (position-id uint))
  (map-get? positions { position-id: position-id })
)

;; Get payout parameters
(define-read-only (get-payout-parameters (basin-id uint))
  (map-get? payout-parameters { basin-id: basin-id })
)

;; Get settlement record
(define-read-only (get-settlement (position-id uint))
  (map-get? settlements { position-id: position-id })
)

;; Get collateral pool info
(define-read-only (get-collateral-pool (basin-id uint) (year uint))
  (map-get? collateral-pool { basin-id: basin-id, year: year })
)

;; Check if user has position
(define-read-only (has-position (holder principal) (position-id uint))
  (default-to false (get exists (map-get? user-positions { holder: holder, position-id: position-id })))
)

;; Get total positions
(define-read-only (get-total-positions)
  (ok (var-get total-positions))
)

;; Get total volume locked
(define-read-only (get-total-volume-locked)
  (ok (var-get total-volume-locked))
)

;; Get total payouts
(define-read-only (get-total-payouts)
  (ok (var-get total-payouts))
)

;; Contract active status
(define-read-only (is-contract-active)
  (ok (var-get contract-active))
)

;; Get contract owner
(define-read-only (get-contract-owner)
  (ok CONTRACT-OWNER)
)
