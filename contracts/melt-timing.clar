;; title: melt-timing
;; version: 1.0.0
;; summary: Determines center-of-mass of flow and forecast skill blend
;; description: Analyzes snowmelt patterns to calculate runoff timing anomalies and integrate
;;              forecast models for hydropower hedging applications

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-INVALID-DATA (err u201))
(define-constant ERR-NO-BASELINE (err u202))
(define-constant ERR-INVALID-BASIN (err u203))
(define-constant ERR-CALCULATION-ERROR (err u204))
(define-constant ERR-INVALID-PERIOD (err u205))
(define-constant ERR-INSUFFICIENT-DATA (err u206))

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant DAYS-PER-YEAR u365)
(define-constant BLOCKS-PER-DAY u144) ;; ~10 min blocks
(define-constant MIN-DATA-POINTS u30)
(define-constant FORECAST-WEIGHT u60) ;; 60% weight for forecast, 40% for observed
(define-constant ANOMALY-THRESHOLD u7) ;; Days deviation threshold

;; Data variables
(define-data-var total-basins uint u0)
(define-data-var total-calculations uint u0)
(define-data-var contract-active bool true)

;; Basin registry
(define-map basins
  { basin-id: uint }
  {
    name: (string-ascii 50),
    historical-center-mass: uint,
    std-deviation: uint,
    total-years: uint,
    last-updated: uint,
    is-active: bool
  }
)

;; Daily flow data
(define-map flow-data
  { basin-id: uint, year: uint, day-of-year: uint }
  {
    flow-volume: uint,
    is-forecast: bool,
    confidence: uint,
    recorded-at: uint
  }
)

;; Annual center-of-mass calculations
(define-map center-of-mass
  { basin-id: uint, year: uint }
  {
    com-day: uint,
    total-volume: uint,
    anomaly-days: int,
    forecast-blend: uint,
    calculation-date: uint,
    data-points: uint
  }
)

;; Forecast model parameters
(define-map forecast-models
  { basin-id: uint }
  {
    model-version: (string-ascii 20),
    skill-score: uint,
    bias-correction: int,
    last-calibrated: uint
  }
)

;; Authorized analysts
(define-map authorized-analysts
  { analyst: principal }
  { is-authorized: bool }
)

;; Public functions

;; Register a new basin
(define-public (register-basin 
    (name (string-ascii 50))
    (historical-center-mass uint)
    (std-deviation uint))
  (let
    (
      (new-basin-id (+ (var-get total-basins) u1))
    )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (< historical-center-mass DAYS-PER-YEAR) ERR-INVALID-DATA)
    
    (map-set basins
      { basin-id: new-basin-id }
      {
        name: name,
        historical-center-mass: historical-center-mass,
        std-deviation: std-deviation,
        total-years: u0,
        last-updated: block-height,
        is-active: true
      }
    )
    (var-set total-basins new-basin-id)
    (ok new-basin-id)
  )
)

;; Submit daily flow data
(define-public (submit-flow-data
    (basin-id uint)
    (year uint)
    (day-of-year uint)
    (flow-volume uint)
    (is-forecast bool)
    (confidence uint))
  (let
    (
      (basin (unwrap! (map-get? basins { basin-id: basin-id }) ERR-INVALID-BASIN))
      (is-analyst (default-to false (get is-authorized (map-get? authorized-analysts { analyst: tx-sender }))))
    )
    (asserts! (or (is-eq tx-sender CONTRACT-OWNER) is-analyst) ERR-NOT-AUTHORIZED)
    (asserts! (get is-active basin) ERR-INVALID-BASIN)
    (asserts! (< day-of-year DAYS-PER-YEAR) ERR-INVALID-DATA)
    (asserts! (<= confidence u100) ERR-INVALID-DATA)
    
    (map-set flow-data
      { basin-id: basin-id, year: year, day-of-year: day-of-year }
      {
        flow-volume: flow-volume,
        is-forecast: is-forecast,
        confidence: confidence,
        recorded-at: block-height
      }
    )
    (ok true)
  )
)

;; Calculate center-of-mass for a year
(define-public (calculate-center-of-mass
    (basin-id uint)
    (year uint)
    (total-volume uint)
    (com-day uint)
    (data-points uint))
  (let
    (
      (basin (unwrap! (map-get? basins { basin-id: basin-id }) ERR-INVALID-BASIN))
      (historical-com (get historical-center-mass basin))
      (anomaly (- (to-int com-day) (to-int historical-com)))
      (is-analyst (default-to false (get is-authorized (map-get? authorized-analysts { analyst: tx-sender }))))
    )
    (asserts! (or (is-eq tx-sender CONTRACT-OWNER) is-analyst) ERR-NOT-AUTHORIZED)
    (asserts! (>= data-points MIN-DATA-POINTS) ERR-INSUFFICIENT-DATA)
    (asserts! (< com-day DAYS-PER-YEAR) ERR-INVALID-DATA)
    
    (map-set center-of-mass
      { basin-id: basin-id, year: year }
      {
        com-day: com-day,
        total-volume: total-volume,
        anomaly-days: anomaly,
        forecast-blend: FORECAST-WEIGHT,
        calculation-date: block-height,
        data-points: data-points
      }
    )
    
    (map-set basins
      { basin-id: basin-id }
      (merge basin {
        last-updated: block-height,
        total-years: (+ (get total-years basin) u1)
      })
    )
    
    (var-set total-calculations (+ (var-get total-calculations) u1))
    (ok anomaly)
  )
)

;; Set forecast model parameters
(define-public (set-forecast-model
    (basin-id uint)
    (model-version (string-ascii 20))
    (skill-score uint)
    (bias-correction int))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (<= skill-score u100) ERR-INVALID-DATA)
    
    (map-set forecast-models
      { basin-id: basin-id }
      {
        model-version: model-version,
        skill-score: skill-score,
        bias-correction: bias-correction,
        last-calibrated: block-height
      }
    )
    (ok true)
  )
)

;; Authorize analyst
(define-public (authorize-analyst (analyst principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (map-set authorized-analysts { analyst: analyst } { is-authorized: true })
    (ok true)
  )
)

;; Update basin status
(define-public (set-basin-status (basin-id uint) (active bool))
  (let
    (
      (basin (unwrap! (map-get? basins { basin-id: basin-id }) ERR-INVALID-BASIN))
    )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (map-set basins
      { basin-id: basin-id }
      (merge basin { is-active: active })
    )
    (ok true)
  )
)

;; Read-only functions

;; Get basin information
(define-read-only (get-basin (basin-id uint))
  (map-get? basins { basin-id: basin-id })
)

;; Get flow data for specific day
(define-read-only (get-flow-data (basin-id uint) (year uint) (day-of-year uint))
  (map-get? flow-data { basin-id: basin-id, year: year, day-of-year: day-of-year })
)

;; Get center-of-mass calculation
(define-read-only (get-center-of-mass (basin-id uint) (year uint))
  (map-get? center-of-mass { basin-id: basin-id, year: year })
)

;; Get forecast model parameters
(define-read-only (get-forecast-model (basin-id uint))
  (map-get? forecast-models { basin-id: basin-id })
)

;; Check if timing anomaly is significant
(define-read-only (is-significant-anomaly (basin-id uint) (year uint))
  (match (map-get? center-of-mass { basin-id: basin-id, year: year })
    com-data
      (let
        (
          (anomaly-abs (if (< (get anomaly-days com-data) 0)
                          (* (get anomaly-days com-data) -1)
                          (get anomaly-days com-data)))
        )
        (ok (>= (to-uint anomaly-abs) ANOMALY-THRESHOLD))
      )
    (err ERR-NO-BASELINE)
  )
)

;; Get anomaly direction (early/late)
(define-read-only (get-anomaly-direction (basin-id uint) (year uint))
  (match (map-get? center-of-mass { basin-id: basin-id, year: year })
    com-data
      (ok (if (< (get anomaly-days com-data) 0) "early" "late"))
    (err ERR-NO-BASELINE)
  )
)

;; Get total basins
(define-read-only (get-total-basins)
  (ok (var-get total-basins))
)

;; Get total calculations
(define-read-only (get-total-calculations)
  (ok (var-get total-calculations))
)

;; Check if analyst is authorized
(define-read-only (is-analyst-authorized (analyst principal))
  (default-to false (get is-authorized (map-get? authorized-analysts { analyst: analyst })))
)

;; Get contract owner
(define-read-only (get-contract-owner)
  (ok CONTRACT-OWNER)
)
