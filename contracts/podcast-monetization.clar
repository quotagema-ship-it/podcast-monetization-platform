;; Podcast Monetization Platform
;; A decentralized system for listeners to tip podcast creators with instant payouts

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-invalid-amount (err u104))
(define-constant err-insufficient-balance (err u105))
(define-constant err-invalid-params (err u106))
(define-constant err-creator-not-found (err u107))
(define-constant err-podcast-not-found (err u108))
(define-constant err-episode-not-found (err u109))
(define-constant err-tip-too-small (err u110))

;; Data Variables
(define-data-var next-creator-id uint u1)
(define-data-var next-podcast-id uint u1)
(define-data-var next-episode-id uint u1)
(define-data-var next-tip-id uint u1)
(define-data-var platform-fee-percentage uint u0)
(define-data-var total-platform-earnings uint u0)
(define-data-var total-creator-earnings uint u0)
(define-data-var total-tips-count uint u0)

;; Data Maps
(define-map creators
  { creator-id: uint }
  {
    principal: principal,
    name: (string-ascii 100),
    bio: (string-utf8 500),
    wallet: principal,
    total-earnings: uint,
    total-tips: uint,
    reputation-score: uint,
    active: bool,
    created-at: uint
  }
)

(define-map creator-by-principal
  { principal: principal }
  { creator-id: uint }
)

(define-map podcasts
  { podcast-id: uint }
  {
    creator-id: uint,
    title: (string-utf8 200),
    description: (string-utf8 1000),
    category: (string-ascii 50),
    minimum-tip: uint,
    total-earnings: uint,
    total-episodes: uint,
    total-tips: uint,
    active: bool,
    created-at: uint
  }
)

(define-map episodes
  { episode-id: uint }
  {
    podcast-id: uint,
    creator-id: uint,
    title: (string-utf8 200),
    description: (string-utf8 1000),
    duration-seconds: uint,
    episode-number: uint,
    total-earnings: uint,
    total-tips: uint,
    active: bool,
    published-at: uint
  }
)

(define-map tips
  { tip-id: uint }
  {
    tipper: principal,
    creator-id: uint,
    podcast-id: uint,
    episode-id: uint,
    amount: uint,
    message: (optional (string-utf8 280)),
    timestamp: uint
  }
)

(define-map listener-stats
  { listener: principal }
  {
    total-tips-sent: uint,
    total-amount-tipped: uint,
    favorite-creator: (optional uint)
  }
)

(define-map creator-podcast-count
  { creator-id: uint }
  { count: uint }
)

(define-map podcast-episodes
  { podcast-id: uint, episode-number: uint }
  { episode-id: uint }
)

;; Public Functions

;; Creator Registration
(define-public (register-creator (name (string-ascii 100)) (bio (string-utf8 500)))
  (let
    (
      (creator-id (var-get next-creator-id))
      (caller tx-sender)
    )
    (asserts! (is-none (map-get? creator-by-principal { principal: caller })) err-already-exists)
    (asserts! (> (len name) u0) err-invalid-params)
    
    (map-set creators
      { creator-id: creator-id }
      {
        principal: caller,
        name: name,
        bio: bio,
        wallet: caller,
        total-earnings: u0,
        total-tips: u0,
        reputation-score: u100,
        active: true,
        created-at: stacks-block-height
      }
    )
    
    (map-set creator-by-principal
      { principal: caller }
      { creator-id: creator-id }
    )
    
    (map-set creator-podcast-count
      { creator-id: creator-id }
      { count: u0 }
    )
    
    (var-set next-creator-id (+ creator-id u1))
    (ok creator-id)
  )
)

;; Update Creator Profile
(define-public (update-creator-profile (name (string-ascii 100)) (bio (string-utf8 500)))
  (let
    (
      (creator-lookup (map-get? creator-by-principal { principal: tx-sender }))
    )
    (asserts! (is-some creator-lookup) err-creator-not-found)
    (let
      (
        (creator-id (get creator-id (unwrap-panic creator-lookup)))
        (creator-data (unwrap! (map-get? creators { creator-id: creator-id }) err-not-found))
      )
      (asserts! (is-eq (get principal creator-data) tx-sender) err-unauthorized)
      (asserts! (> (len name) u0) err-invalid-params)
      
      (map-set creators
        { creator-id: creator-id }
        (merge creator-data { name: name, bio: bio })
      )
      (ok true)
    )
  )
)

;; Register Podcast
(define-public (register-podcast 
    (title (string-utf8 200)) 
    (description (string-utf8 1000)) 
    (category (string-ascii 50))
    (minimum-tip uint)
  )
  (let
    (
      (creator-lookup (map-get? creator-by-principal { principal: tx-sender }))
    )
    (asserts! (is-some creator-lookup) err-creator-not-found)
    (let
      (
        (creator-id (get creator-id (unwrap-panic creator-lookup)))
        (podcast-id (var-get next-podcast-id))
        (podcast-count-data (unwrap! (map-get? creator-podcast-count { creator-id: creator-id }) err-not-found))
      )
      (asserts! (> (len title) u0) err-invalid-params)
      
      (map-set podcasts
        { podcast-id: podcast-id }
        {
          creator-id: creator-id,
          title: title,
          description: description,
          category: category,
          minimum-tip: minimum-tip,
          total-earnings: u0,
          total-episodes: u0,
          total-tips: u0,
          active: true,
          created-at: stacks-block-height
        }
      )
      
      (map-set creator-podcast-count
        { creator-id: creator-id }
        { count: (+ (get count podcast-count-data) u1) }
      )
      
      (var-set next-podcast-id (+ podcast-id u1))
      (ok podcast-id)
    )
  )
)

;; Add Episode
(define-public (add-episode
    (podcast-id uint)
    (title (string-utf8 200))
    (description (string-utf8 1000))
    (duration-seconds uint)
    (episode-number uint)
  )
  (let
    (
      (podcast-data (unwrap! (map-get? podcasts { podcast-id: podcast-id }) err-podcast-not-found))
      (creator-lookup (map-get? creator-by-principal { principal: tx-sender }))
    )
    (asserts! (is-some creator-lookup) err-creator-not-found)
    (let
      (
        (creator-id (get creator-id (unwrap-panic creator-lookup)))
        (episode-id (var-get next-episode-id))
      )
      (asserts! (is-eq (get creator-id podcast-data) creator-id) err-unauthorized)
      (asserts! (> (len title) u0) err-invalid-params)
      (asserts! (> duration-seconds u0) err-invalid-params)
      
      (map-set episodes
        { episode-id: episode-id }
        {
          podcast-id: podcast-id,
          creator-id: creator-id,
          title: title,
          description: description,
          duration-seconds: duration-seconds,
          episode-number: episode-number,
          total-earnings: u0,
          total-tips: u0,
          active: true,
          published-at: stacks-block-height
        }
      )
      
      (map-set podcast-episodes
        { podcast-id: podcast-id, episode-number: episode-number }
        { episode-id: episode-id }
      )
      
      (map-set podcasts
        { podcast-id: podcast-id }
        (merge podcast-data { total-episodes: (+ (get total-episodes podcast-data) u1) })
      )
      
      (var-set next-episode-id (+ episode-id u1))
      (ok episode-id)
    )
  )
)

;; Tip Episode
(define-public (tip-episode (episode-id uint) (amount uint) (message (optional (string-utf8 280))))
  (let
    (
      (episode-data (unwrap! (map-get? episodes { episode-id: episode-id }) err-episode-not-found))
      (podcast-data (unwrap! (map-get? podcasts { podcast-id: (get podcast-id episode-data) }) err-podcast-not-found))
      (creator-data (unwrap! (map-get? creators { creator-id: (get creator-id episode-data) }) err-creator-not-found))
      (tip-id (var-get next-tip-id))
      (tipper tx-sender)
    )
    (asserts! (get active episode-data) err-not-found)
    (asserts! (get active podcast-data) err-not-found)
    (asserts! (get active creator-data) err-not-found)
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (>= amount (get minimum-tip podcast-data)) err-tip-too-small)
    
    ;; Transfer tip to creator
    (try! (stx-transfer? amount tipper (get wallet creator-data)))
    
    ;; Record tip
    (map-set tips
      { tip-id: tip-id }
      {
        tipper: tipper,
        creator-id: (get creator-id episode-data),
        podcast-id: (get podcast-id episode-data),
        episode-id: episode-id,
        amount: amount,
        message: message,
        timestamp: stacks-block-height
      }
    )
    
    ;; Update episode stats
    (map-set episodes
      { episode-id: episode-id }
      (merge episode-data {
        total-earnings: (+ (get total-earnings episode-data) amount),
        total-tips: (+ (get total-tips episode-data) u1)
      })
    )
    
    ;; Update podcast stats
    (map-set podcasts
      { podcast-id: (get podcast-id episode-data) }
      (merge podcast-data {
        total-earnings: (+ (get total-earnings podcast-data) amount),
        total-tips: (+ (get total-tips podcast-data) u1)
      })
    )
    
    ;; Update creator stats
    (map-set creators
      { creator-id: (get creator-id episode-data) }
      (merge creator-data {
        total-earnings: (+ (get total-earnings creator-data) amount),
        total-tips: (+ (get total-tips creator-data) u1),
        reputation-score: (+ (get reputation-score creator-data) u1)
      })
    )
    
    ;; Update listener stats
    (match (map-get? listener-stats { listener: tipper })
      listener-data
        (map-set listener-stats
          { listener: tipper }
          {
            total-tips-sent: (+ (get total-tips-sent listener-data) u1),
            total-amount-tipped: (+ (get total-amount-tipped listener-data) amount),
            favorite-creator: (some (get creator-id episode-data))
          }
        )
      (map-set listener-stats
        { listener: tipper }
        {
          total-tips-sent: u1,
          total-amount-tipped: amount,
          favorite-creator: (some (get creator-id episode-data))
        }
      )
    )
    
    ;; Update platform stats
    (var-set total-creator-earnings (+ (var-get total-creator-earnings) amount))
    (var-set total-tips-count (+ (var-get total-tips-count) u1))
    (var-set next-tip-id (+ tip-id u1))
    
    (ok tip-id)
  )
)

;; Tip Creator Directly
(define-public (tip-creator-direct (creator-id uint) (amount uint) (message (optional (string-utf8 280))))
  (let
    (
      (creator-data (unwrap! (map-get? creators { creator-id: creator-id }) err-creator-not-found))
      (tip-id (var-get next-tip-id))
      (tipper tx-sender)
    )
    (asserts! (get active creator-data) err-not-found)
    (asserts! (> amount u0) err-invalid-amount)
    
    ;; Transfer tip to creator
    (try! (stx-transfer? amount tipper (get wallet creator-data)))
    
    ;; Record tip
    (map-set tips
      { tip-id: tip-id }
      {
        tipper: tipper,
        creator-id: creator-id,
        podcast-id: u0,
        episode-id: u0,
        amount: amount,
        message: message,
        timestamp: stacks-block-height
      }
    )
    
    ;; Update creator stats
    (map-set creators
      { creator-id: creator-id }
      (merge creator-data {
        total-earnings: (+ (get total-earnings creator-data) amount),
        total-tips: (+ (get total-tips creator-data) u1),
        reputation-score: (+ (get reputation-score creator-data) u1)
      })
    )
    
    ;; Update listener stats
    (match (map-get? listener-stats { listener: tipper })
      listener-data
        (map-set listener-stats
          { listener: tipper }
          {
            total-tips-sent: (+ (get total-tips-sent listener-data) u1),
            total-amount-tipped: (+ (get total-amount-tipped listener-data) amount),
            favorite-creator: (some creator-id)
          }
        )
      (map-set listener-stats
        { listener: tipper }
        {
          total-tips-sent: u1,
          total-amount-tipped: amount,
          favorite-creator: (some creator-id)
        }
      )
    )
    
    ;; Update platform stats
    (var-set total-creator-earnings (+ (var-get total-creator-earnings) amount))
    (var-set total-tips-count (+ (var-get total-tips-count) u1))
    (var-set next-tip-id (+ tip-id u1))
    
    (ok tip-id)
  )
)

;; Toggle Creator Active Status
(define-public (toggle-creator-status)
  (let
    (
      (creator-lookup (map-get? creator-by-principal { principal: tx-sender }))
    )
    (asserts! (is-some creator-lookup) err-creator-not-found)
    (let
      (
        (creator-id (get creator-id (unwrap-panic creator-lookup)))
        (creator-data (unwrap! (map-get? creators { creator-id: creator-id }) err-not-found))
      )
      (asserts! (is-eq (get principal creator-data) tx-sender) err-unauthorized)
      
      (map-set creators
        { creator-id: creator-id }
        (merge creator-data { active: (not (get active creator-data)) })
      )
      (ok true)
    )
  )
)

;; Toggle Podcast Active Status
(define-public (toggle-podcast-status (podcast-id uint))
  (let
    (
      (podcast-data (unwrap! (map-get? podcasts { podcast-id: podcast-id }) err-podcast-not-found))
      (creator-lookup (map-get? creator-by-principal { principal: tx-sender }))
    )
    (asserts! (is-some creator-lookup) err-creator-not-found)
    (let
      (
        (creator-id (get creator-id (unwrap-panic creator-lookup)))
      )
      (asserts! (is-eq (get creator-id podcast-data) creator-id) err-unauthorized)
      
      (map-set podcasts
        { podcast-id: podcast-id }
        (merge podcast-data { active: (not (get active podcast-data)) })
      )
      (ok true)
    )
  )
)

;; Toggle Episode Active Status
(define-public (toggle-episode-status (episode-id uint))
  (let
    (
      (episode-data (unwrap! (map-get? episodes { episode-id: episode-id }) err-episode-not-found))
      (creator-lookup (map-get? creator-by-principal { principal: tx-sender }))
    )
    (asserts! (is-some creator-lookup) err-creator-not-found)
    (let
      (
        (creator-id (get creator-id (unwrap-panic creator-lookup)))
      )
      (asserts! (is-eq (get creator-id episode-data) creator-id) err-unauthorized)
      
      (map-set episodes
        { episode-id: episode-id }
        (merge episode-data { active: (not (get active episode-data)) })
      )
      (ok true)
    )
  )
)

;; Read-only Functions

;; Get Creator by Principal
(define-read-only (get-creator-by-principal (creator-principal principal))
  (match (map-get? creator-by-principal { principal: creator-principal })
    lookup (map-get? creators { creator-id: (get creator-id lookup) })
    none
  )
)

;; Get Creator by ID
(define-read-only (get-creator (creator-id uint))
  (map-get? creators { creator-id: creator-id })
)

;; Get Podcast
(define-read-only (get-podcast (podcast-id uint))
  (map-get? podcasts { podcast-id: podcast-id })
)

;; Get Episode
(define-read-only (get-episode (episode-id uint))
  (map-get? episodes { episode-id: episode-id })
)

;; Get Tip
(define-read-only (get-tip (tip-id uint))
  (map-get? tips { tip-id: tip-id })
)

;; Get Listener Stats
(define-read-only (get-listener-stats (listener principal))
  (map-get? listener-stats { listener: listener })
)

;; Get Episode by Podcast and Number
(define-read-only (get-episode-by-number (podcast-id uint) (episode-number uint))
  (match (map-get? podcast-episodes { podcast-id: podcast-id, episode-number: episode-number })
    episode-ref (map-get? episodes { episode-id: (get episode-id episode-ref) })
    none
  )
)

;; Get Creator Podcast Count
(define-read-only (get-creator-podcast-count (creator-id uint))
  (default-to { count: u0 } (map-get? creator-podcast-count { creator-id: creator-id }))
)

;; Get Platform Stats
(define-read-only (get-platform-stats)
  (ok {
    total-creators: (- (var-get next-creator-id) u1),
    total-podcasts: (- (var-get next-podcast-id) u1),
    total-episodes: (- (var-get next-episode-id) u1),
    total-tips: (var-get total-tips-count),
    total-earnings: (var-get total-creator-earnings),
    platform-fee-percentage: (var-get platform-fee-percentage)
  })
)

;; Get Next IDs
(define-read-only (get-next-creator-id)
  (ok (var-get next-creator-id))
)

(define-read-only (get-next-podcast-id)
  (ok (var-get next-podcast-id))
)

(define-read-only (get-next-episode-id)
  (ok (var-get next-episode-id))
)

(define-read-only (get-next-tip-id)
  (ok (var-get next-tip-id))
)

;; title: podcast-monetization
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

