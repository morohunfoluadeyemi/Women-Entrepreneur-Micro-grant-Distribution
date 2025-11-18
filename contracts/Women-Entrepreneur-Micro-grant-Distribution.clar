(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_INVALID_AMOUNT (err u101))
(define-constant ERR_INSUFFICIENT_FUNDS (err u102))
(define-constant ERR_GROUP_NOT_FOUND (err u103))
(define-constant ERR_ALREADY_MEMBER (err u104))
(define-constant ERR_NOT_GROUP_MEMBER (err u105))
(define-constant ERR_MILESTONE_NOT_MET (err u106))
(define-constant ERR_GRANT_ALREADY_CLAIMED (err u107))
(define-constant ERR_GROUP_FULL (err u108))

(define-constant ERR_CANNOT_ENDORSE_SELF (err u109))
(define-constant ERR_ALREADY_ENDORSED (err u110))
(define-constant ERR_ENDORSEMENT_COOLDOWN (err u111))
(define-constant ENDORSEMENT_COOLDOWN_BLOCKS u144)
(define-constant MIN_REPUTATION_SCORE u0)

(define-constant CONTRACT_OWNER tx-sender)
(define-constant MAX_GROUP_SIZE u5)
(define-constant MILESTONE_BLOCKS u144)

(define-constant ERR_INVALID_MULTIPLIER (err u112))
(define-constant ERR_POOL_NOT_FOUND (err u113))
(define-constant ERR_ALREADY_CLAIMED_MATCH (err u114))
(define-constant ERR_TIER_NOT_QUALIFIED (err u115))

(define-data-var total-matching-pools uint u0)

(define-data-var total-groups uint u0)
(define-data-var contract-balance uint u0)

(define-map groups uint {
    leader: principal,
    members: (list 5 principal),
    member-count: uint,
    grant-amount: uint,
    milestones-met: uint,
    created-at: uint,
    active: bool
})

(define-map member-groups principal uint)
(define-map group-milestones { group-id: uint, member: principal } {
    last-check-in: uint,
    progress-score: uint,
    milestones-completed: uint
})

(define-map grant-claims { group-id: uint, member: principal } {
    amount-claimed: uint,
    last-claim-block: uint
})

(define-public (create-group (grant-amount uint))
    (let (
        (group-id (+ (var-get total-groups) u1))
        (creator tx-sender)
    )
        (asserts! (> grant-amount u0) ERR_INVALID_AMOUNT)
        (asserts! (is-none (map-get? member-groups creator)) ERR_ALREADY_MEMBER)
        
        (map-set groups group-id {
            leader: creator,
            members: (list creator),
            member-count: u1,
            grant-amount: grant-amount,
            milestones-met: u0,
            created-at: stacks-block-height,
            active: true
        })
        
        (map-set member-groups creator group-id)
        (var-set total-groups group-id)
        (ok group-id)
    )
)

(define-public (join-group (group-id uint))
    (let (
        (group-data (unwrap! (map-get? groups group-id) ERR_GROUP_NOT_FOUND))
        (joiner tx-sender)
    )
        (asserts! (is-none (map-get? member-groups joiner)) ERR_ALREADY_MEMBER)
        (asserts! (< (get member-count group-data) MAX_GROUP_SIZE) ERR_GROUP_FULL)
        (asserts! (get active group-data) ERR_GROUP_NOT_FOUND)
        
        (map-set groups group-id (merge group-data {
            members: (unwrap! (as-max-len? (append (get members group-data) joiner) u5) ERR_GROUP_FULL),
            member-count: (+ (get member-count group-data) u1)
        }))
        
        (map-set member-groups joiner group-id)
        (ok true)
    )
)

(define-public (deposit-funds (amount uint))
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (asserts! (> amount u0) ERR_INVALID_AMOUNT)
        (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
        (var-set contract-balance (+ (var-get contract-balance) amount))
        (ok true)
    )
)

(define-public (report-milestone (group-id uint) (progress-score uint))
    (let (
        (group-data (unwrap! (map-get? groups group-id) ERR_GROUP_NOT_FOUND))
        (reporter tx-sender)
        (current-milestone (default-to {
            last-check-in: u0,
            progress-score: u0,
            milestones-completed: u0
        } (map-get? group-milestones { group-id: group-id, member: reporter })))
    )
        (asserts! (is-some (index-of (get members group-data) reporter)) ERR_NOT_GROUP_MEMBER)
        (asserts! (get active group-data) ERR_GROUP_NOT_FOUND)
        (asserts! (<= progress-score u100) ERR_INVALID_AMOUNT)
        
        (map-set group-milestones { group-id: group-id, member: reporter } {
            last-check-in: stacks-block-height,
            progress-score: progress-score,
            milestones-completed: (if (>= progress-score u80) 
                (+ (get milestones-completed current-milestone) u1) 
                (get milestones-completed current-milestone))
        })
        (ok true)
    )
)

(define-public (claim-grant (group-id uint))
    (let (
        (group-data (unwrap! (map-get? groups group-id) ERR_GROUP_NOT_FOUND))
        (claimer tx-sender)
        (member-milestone (unwrap! (map-get? group-milestones { group-id: group-id, member: claimer }) ERR_NOT_GROUP_MEMBER))
        (claim-data (default-to { amount-claimed: u0, last-claim-block: u0 } 
            (map-get? grant-claims { group-id: group-id, member: claimer })))
        (grant-per-member (/ (get grant-amount group-data) (get member-count group-data)))
    )
        (asserts! (is-some (index-of (get members group-data) claimer)) ERR_NOT_GROUP_MEMBER)
        (asserts! (get active group-data) ERR_GROUP_NOT_FOUND)
        (asserts! (>= (get milestones-completed member-milestone) u1) ERR_MILESTONE_NOT_MET)
        (asserts! (> (- stacks-block-height (get last-claim-block claim-data)) MILESTONE_BLOCKS) ERR_GRANT_ALREADY_CLAIMED)
        (asserts! (>= (var-get contract-balance) grant-per-member) ERR_INSUFFICIENT_FUNDS)
        
        (try! (as-contract (stx-transfer? grant-per-member tx-sender claimer)))
        (var-set contract-balance (- (var-get contract-balance) grant-per-member))
        
        (map-set grant-claims { group-id: group-id, member: claimer } {
            amount-claimed: (+ (get amount-claimed claim-data) grant-per-member),
            last-claim-block: stacks-block-height
        })
        (ok grant-per-member)
    )
)

(define-public (validate-group-progress (group-id uint))
    (let (
        (group-data (unwrap! (map-get? groups group-id) ERR_GROUP_NOT_FOUND))
        (validator tx-sender)
    )
        (asserts! (is-eq validator (get leader group-data)) ERR_UNAUTHORIZED)
        (asserts! (get active group-data) ERR_GROUP_NOT_FOUND)
        
        (map-set groups group-id (merge group-data {
            milestones-met: (+ (get milestones-met group-data) u1)
        }))
        (ok true)
    )
)

(define-read-only (get-group-info (group-id uint))
    (map-get? groups group-id)
)

(define-read-only (get-member-group (member principal))
    (map-get? member-groups member)
)

(define-read-only (get-member-progress (group-id uint) (member principal))
    (map-get? group-milestones { group-id: group-id, member: member })
)

(define-read-only (get-claim-info (group-id uint) (member principal))
    (map-get? grant-claims { group-id: group-id, member: member })
)

(define-read-only (get-contract-balance)
    (var-get contract-balance)
)

(define-read-only (get-total-groups)
    (var-get total-groups)
)

(define-map member-reputation principal {
    total-endorsements: uint,
    reputation-score: uint,
    last-endorsement-received: uint
})

(define-map endorsement-history { endorser: principal, endorsed: principal, group-id: uint } {
    timestamp: uint,
    strength: uint
})

(define-public (endorse-member (endorsed-member principal) (group-id uint) (strength uint))
    (let (
        (endorser tx-sender)
        (group-data (unwrap! (map-get? groups group-id) ERR_GROUP_NOT_FOUND))
        (endorsed-rep (default-to { 
            total-endorsements: u0, 
            reputation-score: u0, 
            last-endorsement-received: u0 
        } (map-get? member-reputation endorsed-member)))
        (endorsement-key { endorser: endorser, endorsed: endorsed-member, group-id: group-id })
    )
        (asserts! (not (is-eq endorser endorsed-member)) ERR_CANNOT_ENDORSE_SELF)
        (asserts! (is-some (index-of (get members group-data) endorser)) ERR_NOT_GROUP_MEMBER)
        (asserts! (is-some (index-of (get members group-data) endorsed-member)) ERR_NOT_GROUP_MEMBER)
        (asserts! (get active group-data) ERR_GROUP_NOT_FOUND)
        (asserts! (and (>= strength u1) (<= strength u10)) ERR_INVALID_AMOUNT)
        (asserts! (is-none (map-get? endorsement-history endorsement-key)) ERR_ALREADY_ENDORSED)
        (asserts! (> (- stacks-block-height (get last-endorsement-received endorsed-rep)) ENDORSEMENT_COOLDOWN_BLOCKS) ERR_ENDORSEMENT_COOLDOWN)
        
        (map-set endorsement-history endorsement-key {
            timestamp: stacks-block-height,
            strength: strength
        })
        
        (map-set member-reputation endorsed-member {
            total-endorsements: (+ (get total-endorsements endorsed-rep) u1),
            reputation-score: (+ (get reputation-score endorsed-rep) (* strength u10)),
            last-endorsement-received: stacks-block-height
        })
        
        (ok true)
    )
)

(define-read-only (get-member-reputation (member principal))
    (default-to { 
        total-endorsements: u0, 
        reputation-score: u0, 
        last-endorsement-received: u0 
    } (map-get? member-reputation member))
)

(define-read-only (get-endorsement-details (endorser principal) (endorsed principal) (group-id uint))
    (map-get? endorsement-history { endorser: endorser, endorsed: endorsed, group-id: group-id })
)

(define-read-only (has-high-reputation (member principal) (threshold uint))
    (>= (get reputation-score (get-member-reputation member)) threshold)
)

(define-map matching-pools uint {
    donor: principal,
    pool-balance: uint,
    tier1-threshold: uint,
    tier1-multiplier: uint,
    tier2-threshold: uint,
    tier2-multiplier: uint,
    tier3-threshold: uint,
    tier3-multiplier: uint,
    active: bool,
    created-at: uint
})

(define-map group-matching-claims { group-id: uint, pool-id: uint } {
    claimed: bool,
    matched-amount: uint,
    tier-achieved: uint,
    claim-block: uint
})

(define-public (create-matching-pool (amount uint) (t1-threshold uint) (t1-mult uint) (t2-threshold uint) (t2-mult uint) (t3-threshold uint) (t3-mult uint))
    (let ((pool-id (+ (var-get total-matching-pools) u1)))
        (asserts! (> amount u0) ERR_INVALID_AMOUNT)
        (asserts! (and (>= t1-mult u10) (<= t1-mult u50)) ERR_INVALID_MULTIPLIER)
        (asserts! (and (>= t2-mult u10) (<= t2-mult u100)) ERR_INVALID_MULTIPLIER)
        (asserts! (and (>= t3-mult u10) (<= t3-mult u200)) ERR_INVALID_MULTIPLIER)
        (asserts! (< t1-threshold t2-threshold) ERR_INVALID_AMOUNT)
        (asserts! (< t2-threshold t3-threshold) ERR_INVALID_AMOUNT)
        (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
        (map-set matching-pools pool-id {
            donor: tx-sender,
            pool-balance: amount,
            tier1-threshold: t1-threshold,
            tier1-multiplier: t1-mult,
            tier2-threshold: t2-threshold,
            tier2-multiplier: t2-mult,
            tier3-threshold: t3-threshold,
            tier3-multiplier: t3-mult,
            active: true,
            created-at: stacks-block-height
        })
        (var-set total-matching-pools pool-id)
        (ok pool-id)
    )
)

(define-public (claim-matching-grant (group-id uint) (pool-id uint))
    (let (
        (group-data (unwrap! (map-get? groups group-id) ERR_GROUP_NOT_FOUND))
        (pool-data (unwrap! (map-get? matching-pools pool-id) ERR_POOL_NOT_FOUND))
        (claimer tx-sender)
        (claim-key { group-id: group-id, pool-id: pool-id })
        (group-score (get milestones-met group-data))
        (tier (if (>= group-score (get tier3-threshold pool-data)) u3
              (if (>= group-score (get tier2-threshold pool-data)) u2
              (if (>= group-score (get tier1-threshold pool-data)) u1 u0))))
        (multiplier (if (is-eq tier u3) (get tier3-multiplier pool-data)
                    (if (is-eq tier u2) (get tier2-multiplier pool-data)
                    (if (is-eq tier u1) (get tier1-multiplier pool-data) u0))))
        (base-grant (/ (get grant-amount group-data) (get member-count group-data)))
        (matched-amount (/ (* base-grant multiplier) u100))
    )
        (asserts! (is-eq claimer (get leader group-data)) ERR_UNAUTHORIZED)
        (asserts! (get active pool-data) ERR_POOL_NOT_FOUND)
        (asserts! (> tier u0) ERR_TIER_NOT_QUALIFIED)
        (asserts! (is-none (map-get? group-matching-claims claim-key)) ERR_ALREADY_CLAIMED_MATCH)
        (asserts! (>= (get pool-balance pool-data) matched-amount) ERR_INSUFFICIENT_FUNDS)
        (try! (as-contract (stx-transfer? matched-amount tx-sender claimer)))
        (map-set matching-pools pool-id (merge pool-data { pool-balance: (- (get pool-balance pool-data) matched-amount) }))
        (map-set group-matching-claims claim-key { claimed: true, matched-amount: matched-amount, tier-achieved: tier, claim-block: stacks-block-height })
        (ok matched-amount)
    )
)

(define-read-only (get-matching-pool-info (pool-id uint))
    (map-get? matching-pools pool-id)
)

(define-read-only (get-group-matching-eligibility (group-id uint) (pool-id uint))
    (let (
        (group-data (unwrap! (map-get? groups group-id) ERR_GROUP_NOT_FOUND))
        (pool-data (unwrap! (map-get? matching-pools pool-id) ERR_POOL_NOT_FOUND))
        (score (get milestones-met group-data))
    )
        (ok {
            qualified: (>= score (get tier1-threshold pool-data)),
            tier: (if (>= score (get tier3-threshold pool-data)) u3
                  (if (>= score (get tier2-threshold pool-data)) u2
                  (if (>= score (get tier1-threshold pool-data)) u1 u0))),
            group-score: score
        })
    )
)

(define-read-only (get-matching-claim-status (group-id uint) (pool-id uint))
    (map-get? group-matching-claims { group-id: group-id, pool-id: pool-id })
)