;; RewardDAO - Teacher Registry Smart Contract
;; This contract manages teacher registration, profiles, and institutional verification

;; Constants
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-TEACHER-NOT-FOUND (err u101))
(define-constant ERR-TEACHER-ALREADY-EXISTS (err u102))
(define-constant ERR-INSTITUTION-NOT-FOUND (err u103))
(define-constant ERR-INSTITUTION-ALREADY-EXISTS (err u104))
(define-constant ERR-INVALID-QUALIFICATION (err u105))
(define-constant ERR-TEACHER-NOT-VERIFIED (err u106))
(define-constant ERR-INSTITUTION-NOT-VERIFIED (err u107))
(define-constant ERR-INVALID-EXPERIENCE (err u108))
(define-constant ERR-MAX-QUALIFICATIONS-REACHED (err u109))
(define-constant ERR-INVALID-EMAIL (err u110))
(define-constant ERR-INVALID-SUBJECT-LIST (err u111))

;; Contract admin
(define-data-var contract-admin principal tx-sender)

;; Counters for unique IDs
(define-data-var teacher-counter uint u0)
(define-data-var institution-counter uint u0)
(define-data-var qualification-counter uint u0)

;; Teacher Registration Data Structure
(define-map teachers
  { teacher-id: uint }
  {
    name: (string-ascii 100),
    email: (string-ascii 100),
    principal-address: principal,
    institution-id: uint,
    subjects: (list 5 (string-ascii 50)),
    years-experience: uint,
    registration-date: uint,
    is-verified: bool,
    total-rewards: uint,
    reputation-score: uint,
    qualification-count: uint,
    last-updated: uint
  }
)

;; Teacher Principal Mapping (for quick lookup)
(define-map teacher-principals
  { teacher-principal: principal }
  { teacher-id: uint }
)

;; Institution Data Structure
(define-map institutions
  { institution-id: uint }
  {
    name: (string-ascii 150),
    institution-type: (string-ascii 50),
    location: (string-ascii 200),
    admin-principal: principal,
    teacher-count: uint,
    is-verified: bool,
    registration-date: uint,
    contact-email: (string-ascii 100)
  }
)

;; Teacher Qualifications
(define-map teacher-qualifications
  { qualification-id: uint }
  {
    teacher-id: uint,
    qualification-type: (string-ascii 50),
    qualification-name: (string-ascii 200),
    issuing-authority: (string-ascii 150),
    issue-date: uint,
    expiry-date: (optional uint),
    is-verified: bool,
    verification-date: (optional uint)
  }
)

;; Teacher Qualification Lookup
(define-map teacher-qualification-lookup
  { teacher-id: uint, qualification-index: uint }
  { qualification-id: uint }
)

;; Institution Teacher Lookup
(define-map institution-teachers
  { institution-id: uint, teacher-index: uint }
  { teacher-id: uint }
)

;; Subject Specializations
(define-map subject-specialists
  { subject: (string-ascii 50) }
  { teacher-count: uint }
)

;; Admin Functions

;; Set new contract admin
(define-public (set-admin (new-admin principal))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR-NOT-AUTHORIZED)
    (var-set contract-admin new-admin)
    (ok true)
  )
)

;; Verify teacher profile
(define-public (verify-teacher (teacher-id uint))
  (let (
    (teacher-info (unwrap! (map-get? teachers { teacher-id: teacher-id }) ERR-TEACHER-NOT-FOUND))
  )
    (begin
      (asserts! (is-eq tx-sender (var-get contract-admin)) ERR-NOT-AUTHORIZED)
      (map-set teachers
        { teacher-id: teacher-id }
        (merge teacher-info {
          is-verified: true,
          last-updated: stacks-block-height
        })
      )
      (ok true)
    )
  )
)

;; Verify institution
(define-public (verify-institution (institution-id uint))
  (let (
    (institution-info (unwrap! (map-get? institutions { institution-id: institution-id }) ERR-INSTITUTION-NOT-FOUND))
  )
    (begin
      (asserts! (is-eq tx-sender (var-get contract-admin)) ERR-NOT-AUTHORIZED)
      (map-set institutions
        { institution-id: institution-id }
        (merge institution-info { is-verified: true })
      )
      (ok true)
    )
  )
)

;; Institution Management Functions

;; Register new institution
(define-public (register-institution 
  (name (string-ascii 150))
  (institution-type (string-ascii 50))
  (location (string-ascii 200))
  (contact-email (string-ascii 100))
)
  (let (
    (new-institution-id (+ (var-get institution-counter) u1))
  )
    (begin
      ;; Update counter
      (var-set institution-counter new-institution-id)
      
      ;; Create institution record
      (map-set institutions
        { institution-id: new-institution-id }
        {
          name: name,
          institution-type: institution-type,
          location: location,
          admin-principal: tx-sender,
          teacher-count: u0,
          is-verified: false,
          registration-date: stacks-block-height,
          contact-email: contact-email
        }
      )
      
      (ok new-institution-id)
    )
  )
)

;; Teacher Registration Functions

;; Register new teacher
(define-public (register-teacher 
  (name (string-ascii 100))
  (email (string-ascii 100))
  (institution-id uint)
  (subjects (list 5 (string-ascii 50)))
  (years-experience uint)
)
  (let (
    (new-teacher-id (+ (var-get teacher-counter) u1))
    (institution-info (unwrap! (map-get? institutions { institution-id: institution-id }) ERR-INSTITUTION-NOT-FOUND))
    (current-teacher-count (get teacher-count institution-info))
  )
    (begin
      ;; Validation checks
      (asserts! (is-none (map-get? teacher-principals { teacher-principal: tx-sender })) ERR-TEACHER-ALREADY-EXISTS)
      (asserts! (> (len subjects) u0) ERR-INVALID-SUBJECT-LIST)
      (asserts! (<= (len subjects) u5) ERR-INVALID-SUBJECT-LIST)
      
      ;; Update counters
      (var-set teacher-counter new-teacher-id)
      
      ;; Create teacher record
      (map-set teachers
        { teacher-id: new-teacher-id }
        {
          name: name,
          email: email,
          principal-address: tx-sender,
          institution-id: institution-id,
          subjects: subjects,
          years-experience: years-experience,
          registration-date: stacks-block-height,
          is-verified: false,
          total-rewards: u0,
          reputation-score: u50, ;; Starting reputation
          qualification-count: u0,
          last-updated: stacks-block-height
        }
      )
      
      ;; Map principal to teacher ID
      (map-set teacher-principals
        { teacher-principal: tx-sender }
        { teacher-id: new-teacher-id }
      )
      
      ;; Add to institution teacher list
      (map-set institution-teachers
        { institution-id: institution-id, teacher-index: current-teacher-count }
        { teacher-id: new-teacher-id }
      )
      
      ;; Update institution teacher count
      (map-set institutions
        { institution-id: institution-id }
        (merge institution-info {
          teacher-count: (+ current-teacher-count u1)
        })
      )
      
      ;; Update subject specialist counts
      (unwrap! (update-subject-counts subjects true) (err u0))
      
      (ok new-teacher-id)
    )
  )
)

;; Update teacher information
(define-public (update-teacher-info 
  (email (string-ascii 100))
  (subjects (list 5 (string-ascii 50)))
  (years-experience uint)
)
  (let (
    (teacher-mapping (unwrap! (map-get? teacher-principals { teacher-principal: tx-sender }) ERR-TEACHER-NOT-FOUND))
    (teacher-id (get teacher-id teacher-mapping))
    (teacher-info (unwrap! (map-get? teachers { teacher-id: teacher-id }) ERR-TEACHER-NOT-FOUND))
    (old-subjects (get subjects teacher-info))
  )
    (begin
      (asserts! (> (len subjects) u0) ERR-INVALID-SUBJECT-LIST)
      (asserts! (<= (len subjects) u5) ERR-INVALID-SUBJECT-LIST)
      
      ;; Update subject counts (remove old, add new)
      (unwrap! (update-subject-counts old-subjects false) (err u0))
      (unwrap! (update-subject-counts subjects true) (err u0))
      
      ;; Update teacher record
      (map-set teachers
        { teacher-id: teacher-id }
        (merge teacher-info {
          email: email,
          subjects: subjects,
          years-experience: years-experience,
          last-updated: stacks-block-height
        })
      )
      
      (ok true)
    )
  )
)

;; Qualification Management

;; Add teacher qualification
(define-public (add-qualification
  (qualification-type (string-ascii 50))
  (qualification-name (string-ascii 200))
  (issuing-authority (string-ascii 150))
  (issue-date uint)
  (expiry-date (optional uint))
)
  (let (
    (teacher-mapping (unwrap! (map-get? teacher-principals { teacher-principal: tx-sender }) ERR-TEACHER-NOT-FOUND))
    (teacher-id (get teacher-id teacher-mapping))
    (teacher-info (unwrap! (map-get? teachers { teacher-id: teacher-id }) ERR-TEACHER-NOT-FOUND))
    (new-qualification-id (+ (var-get qualification-counter) u1))
    (current-qual-count (get qualification-count teacher-info))
  )
    (begin
      (asserts! (< current-qual-count u10) ERR-MAX-QUALIFICATIONS-REACHED)
      
      ;; Update counter
      (var-set qualification-counter new-qualification-id)
      
      ;; Create qualification record
      (map-set teacher-qualifications
        { qualification-id: new-qualification-id }
        {
          teacher-id: teacher-id,
          qualification-type: qualification-type,
          qualification-name: qualification-name,
          issuing-authority: issuing-authority,
          issue-date: issue-date,
          expiry-date: expiry-date,
          is-verified: false,
          verification-date: none
        }
      )
      
      ;; Add to teacher qualification lookup
      (map-set teacher-qualification-lookup
        { teacher-id: teacher-id, qualification-index: current-qual-count }
        { qualification-id: new-qualification-id }
      )
      
      ;; Update teacher qualification count
      (map-set teachers
        { teacher-id: teacher-id }
        (merge teacher-info {
          qualification-count: (+ current-qual-count u1),
          last-updated: stacks-block-height
        })
      )
      
      (ok new-qualification-id)
    )
  )
)

;; Verify qualification (admin or institution admin)
(define-public (verify-qualification (qualification-id uint))
  (let (
    (qualification-info (unwrap! (map-get? teacher-qualifications { qualification-id: qualification-id }) ERR-INVALID-QUALIFICATION))
    (teacher-info (unwrap! (map-get? teachers { teacher-id: (get teacher-id qualification-info) }) ERR-TEACHER-NOT-FOUND))
    (institution-info (unwrap! (map-get? institutions { institution-id: (get institution-id teacher-info) }) ERR-INSTITUTION-NOT-FOUND))
  )
    (begin
      ;; Only admin or institution admin can verify
      (asserts! (or (is-eq tx-sender (var-get contract-admin))
                    (is-eq tx-sender (get admin-principal institution-info))) ERR-NOT-AUTHORIZED)
      
      (map-set teacher-qualifications
        { qualification-id: qualification-id }
        (merge qualification-info {
          is-verified: true,
          verification-date: (some stacks-block-height)
        })
      )
      
      (ok true)
    )
  )
)

;; Helper Functions

;; Update subject specialist counts
(define-private (update-subject-counts (subjects (list 5 (string-ascii 50))) (increment bool))
  (begin
    ;; Simple approach - update each subject that exists in the list
    (fold update-subject-count-fold subjects { increment: increment, success: true })
    (ok true)
  )
)

;; Helper function for fold operation
(define-private (update-subject-count-fold (subject (string-ascii 50)) (acc { increment: bool, success: bool }))
  (begin
    (if (get success acc)
      (begin
        (let (
          (current-count (default-to u0 (get teacher-count (map-get? subject-specialists { subject: subject }))))
          (new-count (if (get increment acc) (+ current-count u1) (- current-count u1)))
        )
          (map-set subject-specialists
            { subject: subject }
            { teacher-count: new-count }
          )
        )
        acc
      )
      acc
    )
  )
)

;; Update teacher rewards (called by reward system)
(define-public (update-teacher-rewards (teacher-id uint) (additional-rewards uint))
  (let (
    (teacher-info (unwrap! (map-get? teachers { teacher-id: teacher-id }) ERR-TEACHER-NOT-FOUND))
  )
    (begin
      ;; Note: In practice, this would be called by the reward-system contract
      ;; For this standalone implementation, we allow direct updates
      (map-set teachers
        { teacher-id: teacher-id }
        (merge teacher-info {
          total-rewards: (+ (get total-rewards teacher-info) additional-rewards),
          reputation-score: (if (< (+ (get reputation-score teacher-info) (/ additional-rewards u10)) u100)
                              (+ (get reputation-score teacher-info) (/ additional-rewards u10))
                              u100),
          last-updated: stacks-block-height
        })
      )
      (ok true)
    )
  )
)

;; Read-only Functions

;; Get teacher information
(define-read-only (get-teacher-info (teacher-id uint))
  (map-get? teachers { teacher-id: teacher-id })
)

;; Get teacher by principal
(define-read-only (get-teacher-by-principal (teacher-principal principal))
  (match (map-get? teacher-principals { teacher-principal: teacher-principal })
    teacher-mapping (map-get? teachers { teacher-id: (get teacher-id teacher-mapping) })
    none
  )
)

;; Get institution information
(define-read-only (get-institution-info (institution-id uint))
  (map-get? institutions { institution-id: institution-id })
)

;; Get institution teachers
(define-read-only (get-institution-teacher (institution-id uint) (teacher-index uint))
  (map-get? institution-teachers { institution-id: institution-id, teacher-index: teacher-index })
)

;; Get teacher qualification
(define-read-only (get-teacher-qualification (teacher-id uint) (qualification-index uint))
  (match (map-get? teacher-qualification-lookup { teacher-id: teacher-id, qualification-index: qualification-index })
    qual-mapping (map-get? teacher-qualifications { qualification-id: (get qualification-id qual-mapping) })
    none
  )
)

;; Get qualification information
(define-read-only (get-qualification-info (qualification-id uint))
  (map-get? teacher-qualifications { qualification-id: qualification-id })
)

;; Check if teacher is verified
(define-read-only (is-teacher-verified (teacher-id uint))
  (match (map-get? teachers { teacher-id: teacher-id })
    teacher-info (ok (get is-verified teacher-info))
    ERR-TEACHER-NOT-FOUND
  )
)

;; Check if institution is verified
(define-read-only (is-institution-verified (institution-id uint))
  (match (map-get? institutions { institution-id: institution-id })
    institution-info (ok (get is-verified institution-info))
    ERR-INSTITUTION-NOT-FOUND
  )
)

;; Get subject specialists count
(define-read-only (get-subject-specialists (subject (string-ascii 50)))
  (default-to u0 (get teacher-count (map-get? subject-specialists { subject: subject })))
)

;; Get contract statistics
(define-read-only (get-contract-stats)
  {
    total-teachers: (var-get teacher-counter),
    total-institutions: (var-get institution-counter),
    total-qualifications: (var-get qualification-counter)
  }
)

;; Get contract admin
(define-read-only (get-contract-admin)
  (var-get contract-admin)
)

;; Get teacher's institution
(define-read-only (get-teacher-institution (teacher-id uint))
  (match (map-get? teachers { teacher-id: teacher-id })
    teacher-info (map-get? institutions { institution-id: (get institution-id teacher-info) })
    none
  )
)

;; title: teacher-registry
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

