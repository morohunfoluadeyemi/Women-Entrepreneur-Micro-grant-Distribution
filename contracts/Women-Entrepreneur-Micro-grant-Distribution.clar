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