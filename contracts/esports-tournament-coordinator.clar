;; Esports Tournament Coordinator Contract
;; Manages player registration, tournament brackets, match schedules,
;; score tracking, and prize distribution for competitive gaming

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-invalid-amount (err u104))
(define-constant err-invalid-status (err u105))
(define-constant err-tournament-full (err u106))
(define-constant err-invalid-score (err u107))

;; Data Variables
(define-data-var player-nonce uint u0)
(define-data-var tournament-nonce uint u0)
(define-data-var match-nonce uint u0)
(define-data-var prize-pool-total uint u0)

;; Data Maps

;; Player Registry
(define-map players
  { player-id: uint }
  {
    address: principal,
    gamer-tag: (string-ascii 50),
    team-name: (string-ascii 50),
    ranking: uint,
    wins: uint,
    losses: uint,
    total-prize-earnings: uint,
    registration-date: uint,
    active: bool
  }
)

;; Player address lookup
(define-map player-addresses
  { address: principal }
  { player-id: uint }
)

;; Tournament Registry
(define-map tournaments
  { tournament-id: uint }
  {
    organizer: principal,
    tournament-name: (string-ascii 100),
    game-title: (string-ascii 50),
    tournament-format: (string-ascii 30),
    max-participants: uint,
    current-participants: uint,
    entry-fee: uint,
    prize-pool: uint,
    start-date: uint,
    status: (string-ascii 20),
    winner: (optional uint)
  }
)

;; Tournament Registrations
(define-map tournament-registrations
  { tournament-id: uint, player-id: uint }
  {
    registration-date: uint,
    seed-number: uint,
    eliminated: bool,
    final-placement: uint
  }
)

;; Match Records
(define-map matches
  { match-id: uint }
  {
    tournament-id: uint,
    round-number: uint,
    player-one: uint,
    player-two: uint,
    player-one-score: uint,
    player-two-score: uint,
    winner: (optional uint),
    scheduled-time: uint,
    match-status: (string-ascii 20),
    stream-url: (string-ascii 200)
  }
)

;; Prize Distribution
(define-map prize-allocations
  { tournament-id: uint, placement: uint }
  {
    prize-amount: uint,
    awarded-to: (optional uint),
    claimed: bool
  }
)

;; Public Functions

;; Register a new player
(define-public (register-player
    (gamer-tag (string-ascii 50))
    (team-name (string-ascii 50))
    (initial-ranking uint)
  )
  (let
    (
      (player-id (+ (var-get player-nonce) u1))
    )
    (asserts! (is-none (map-get? player-addresses { address: tx-sender })) err-already-exists)
    
    (map-set players
      { player-id: player-id }
      {
        address: tx-sender,
        gamer-tag: gamer-tag,
        team-name: team-name,
        ranking: initial-ranking,
        wins: u0,
        losses: u0,
        total-prize-earnings: u0,
        registration-date: block-height,
        active: true
      }
    )
    
    (map-set player-addresses
      { address: tx-sender }
      { player-id: player-id }
    )
    
    (var-set player-nonce player-id)
    (ok player-id)
  )
)

;; Create a new tournament
(define-public (create-tournament
    (tournament-name (string-ascii 100))
    (game-title (string-ascii 50))
    (tournament-format (string-ascii 30))
    (max-participants uint)
    (entry-fee uint)
    (initial-prize-pool uint)
    (start-date uint)
  )
  (let
    (
      (tournament-id (+ (var-get tournament-nonce) u1))
    )
    (map-set tournaments
      { tournament-id: tournament-id }
      {
        organizer: tx-sender,
        tournament-name: tournament-name,
        game-title: game-title,
        tournament-format: tournament-format,
        max-participants: max-participants,
        current-participants: u0,
        entry-fee: entry-fee,
        prize-pool: initial-prize-pool,
        start-date: start-date,
        status: "registration",
        winner: none
      }
    )
    
    (var-set tournament-nonce tournament-id)
    (ok tournament-id)
  )
)

;; Register player for tournament
(define-public (register-for-tournament
    (tournament-id uint)
    (player-id uint)
  )
  (let
    (
      (tournament (unwrap! (map-get? tournaments { tournament-id: tournament-id }) err-not-found))
      (player (unwrap! (map-get? players { player-id: player-id }) err-not-found))
    )
    (asserts! (is-eq (get address player) tx-sender) err-unauthorized)
    (asserts! (< (get current-participants tournament) (get max-participants tournament)) err-tournament-full)
    (asserts! (is-eq (get status tournament) "registration") err-invalid-status)
    
    (map-set tournament-registrations
      { tournament-id: tournament-id, player-id: player-id }
      {
        registration-date: block-height,
        seed-number: (+ (get current-participants tournament) u1),
        eliminated: false,
        final-placement: u0
      }
    )
    
    (map-set tournaments
      { tournament-id: tournament-id }
      (merge tournament {
        current-participants: (+ (get current-participants tournament) u1),
        prize-pool: (+ (get prize-pool tournament) (get entry-fee tournament))
      })
    )
    
    (ok true)
  )
)

;; Create a match
(define-public (create-match
    (tournament-id uint)
    (round-number uint)
    (player-one uint)
    (player-two uint)
    (scheduled-time uint)
    (stream-url (string-ascii 200))
  )
  (let
    (
      (match-id (+ (var-get match-nonce) u1))
      (tournament (unwrap! (map-get? tournaments { tournament-id: tournament-id }) err-not-found))
    )
    (asserts! (is-eq (get organizer tournament) tx-sender) err-unauthorized)
    
    (map-set matches
      { match-id: match-id }
      {
        tournament-id: tournament-id,
        round-number: round-number,
        player-one: player-one,
        player-two: player-two,
        player-one-score: u0,
        player-two-score: u0,
        winner: none,
        scheduled-time: scheduled-time,
        match-status: "scheduled",
        stream-url: stream-url
      }
    )
    
    (var-set match-nonce match-id)
    (ok match-id)
  )
)

;; Record match result
(define-public (record-match-result
    (match-id uint)
    (player-one-score uint)
    (player-two-score uint)
  )
  (let
    (
      (match (unwrap! (map-get? matches { match-id: match-id }) err-not-found))
      (tournament (unwrap! (map-get? tournaments { tournament-id: (get tournament-id match) }) err-not-found))
      (winner-id (if (> player-one-score player-two-score) (get player-one match) (get player-two match)))
      (loser-id (if (> player-one-score player-two-score) (get player-two match) (get player-one match)))
    )
    (asserts! (is-eq (get organizer tournament) tx-sender) err-unauthorized)
    (asserts! (or (> player-one-score player-two-score) (> player-two-score player-one-score)) err-invalid-score)
    
    (map-set matches
      { match-id: match-id }
      (merge match {
        player-one-score: player-one-score,
        player-two-score: player-two-score,
        winner: (some winner-id),
        match-status: "completed"
      })
    )
    
    ;; Update player stats
    (try! (update-player-stats winner-id true))
    (try! (update-player-stats loser-id false))
    
    (ok winner-id)
  )
)

;; Update player statistics
(define-private (update-player-stats (player-id uint) (won bool))
  (let
    (
      (player (unwrap! (map-get? players { player-id: player-id }) err-not-found))
    )
    (if won
      (map-set players
        { player-id: player-id }
        (merge player { wins: (+ (get wins player) u1) })
      )
      (map-set players
        { player-id: player-id }
        (merge player { losses: (+ (get losses player) u1) })
      )
    )
    (ok true)
  )
)

;; Set prize allocation
(define-public (set-prize-allocation
    (tournament-id uint)
    (placement uint)
    (prize-amount uint)
  )
  (let
    (
      (tournament (unwrap! (map-get? tournaments { tournament-id: tournament-id }) err-not-found))
    )
    (asserts! (is-eq (get organizer tournament) tx-sender) err-unauthorized)
    
    (map-set prize-allocations
      { tournament-id: tournament-id, placement: placement }
      {
        prize-amount: prize-amount,
        awarded-to: none,
        claimed: false
      }
    )
    (ok true)
  )
)

;; Award prize to player
(define-public (award-prize
    (tournament-id uint)
    (placement uint)
    (player-id uint)
  )
  (let
    (
      (tournament (unwrap! (map-get? tournaments { tournament-id: tournament-id }) err-not-found))
      (prize (unwrap! (map-get? prize-allocations { tournament-id: tournament-id, placement: placement }) err-not-found))
      (player (unwrap! (map-get? players { player-id: player-id }) err-not-found))
    )
    (asserts! (is-eq (get organizer tournament) tx-sender) err-unauthorized)
    
    (map-set prize-allocations
      { tournament-id: tournament-id, placement: placement }
      (merge prize {
        awarded-to: (some player-id),
        claimed: true
      })
    )
    
    (map-set players
      { player-id: player-id }
      (merge player {
        total-prize-earnings: (+ (get total-prize-earnings player) (get prize-amount prize))
      })
    )
    
    (ok true)
  )
)

;; Update tournament status
(define-public (update-tournament-status
    (tournament-id uint)
    (new-status (string-ascii 20))
  )
  (let
    (
      (tournament (unwrap! (map-get? tournaments { tournament-id: tournament-id }) err-not-found))
    )
    (asserts! (is-eq (get organizer tournament) tx-sender) err-unauthorized)
    
    (map-set tournaments
      { tournament-id: tournament-id }
      (merge tournament { status: new-status })
    )
    (ok true)
  )
)

;; Set tournament winner
(define-public (set-tournament-winner
    (tournament-id uint)
    (winner-player-id uint)
  )
  (let
    (
      (tournament (unwrap! (map-get? tournaments { tournament-id: tournament-id }) err-not-found))
    )
    (asserts! (is-eq (get organizer tournament) tx-sender) err-unauthorized)
    
    (map-set tournaments
      { tournament-id: tournament-id }
      (merge tournament {
        winner: (some winner-player-id),
        status: "completed"
      })
    )
    (ok true)
  )
)

;; Read-only Functions

;; Get player details
(define-read-only (get-player (player-id uint))
  (ok (map-get? players { player-id: player-id }))
)

;; Get player by address
(define-read-only (get-player-by-address (address principal))
  (ok (map-get? player-addresses { address: address }))
)

;; Get tournament details
(define-read-only (get-tournament (tournament-id uint))
  (ok (map-get? tournaments { tournament-id: tournament-id }))
)

;; Get match details
(define-read-only (get-match (match-id uint))
  (ok (map-get? matches { match-id: match-id }))
)

;; Get tournament registration
(define-read-only (get-tournament-registration (tournament-id uint) (player-id uint))
  (ok (map-get? tournament-registrations { tournament-id: tournament-id, player-id: player-id }))
)

;; Get prize allocation
(define-read-only (get-prize-allocation (tournament-id uint) (placement uint))
  (ok (map-get? prize-allocations { tournament-id: tournament-id, placement: placement }))
)

;; Get player count
(define-read-only (get-player-count)
  (ok (var-get player-nonce))
)

;; Get tournament count
(define-read-only (get-tournament-count)
  (ok (var-get tournament-nonce))
)

;; Get match count
(define-read-only (get-match-count)
  (ok (var-get match-nonce))
)


;; title: esports-tournament-coordinator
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

