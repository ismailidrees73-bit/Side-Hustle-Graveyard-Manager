;; Tutorial Hell Escape Velocity Calculator
;; Measures the gap between courses completed and actual projects shipped

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-not-found (err u200))
(define-constant err-unauthorized (err u201))
(define-constant err-invalid-input (err u202))
(define-constant err-already-exists (err u203))
(define-constant err-division-by-zero (err u204))

;; Data Variables
(define-data-var course-id-nonce uint u0)
(define-data-var total-courses uint u0)
(define-data-var total-projects uint u0)
(define-data-var total-hours-in-tutorials uint u0)

;; Implementation status constants
(define-constant status-not-started u1)
(define-constant status-in-progress u2)
(define-constant status-completed u3)
(define-constant status-abandoned u4)

;; Data Maps
(define-map course-records
  { course-id: uint }
  {
    developer: principal,
    course-name: (string-ascii 200),
    platform: (string-ascii 50),
    completion-date: uint,
    time-invested-hours: uint,
    projects-built: uint,
    implementation-status: uint,
    practical-value-rating: uint,
    breakthrough-moment: bool,
    notes: (string-ascii 500),
    created-at: uint
  }
)

(define-map developer-courses
  { developer: principal, index: uint }
  { course-id: uint }
)

(define-map developer-course-count
  { developer: principal }
  { count: uint }
)

(define-map developer-stats
  { developer: principal }
  {
    total-courses: uint,
    total-projects: uint,
    total-hours: uint,
    breakthroughs: uint,
    last-updated: uint
  }
)

;; Read-only functions
(define-read-only (get-course-record (course-id uint))
  (map-get? course-records { course-id: course-id })
)

(define-read-only (get-total-courses)
  (var-get total-courses)
)

(define-read-only (get-total-projects)
  (var-get total-projects)
)

(define-read-only (get-developer-course-count (developer principal))
  (default-to u0 (get count (map-get? developer-course-count { developer: developer })))
)

(define-read-only (get-developer-course-id (developer principal) (index uint))
  (map-get? developer-courses { developer: developer, index: index })
)

(define-read-only (get-developer-stats (developer principal))
  (map-get? developer-stats { developer: developer })
)

(define-read-only (calculate-tutorial-hell-coefficient (developer principal))
  (match (map-get? developer-stats { developer: developer })
    stats
      (let
        (
          (courses (get total-courses stats))
          (projects (get total-projects stats))
        )
        (if (> projects u0)
          (ok (/ (* courses u100) projects))
          (if (> courses u0)
            (ok u999999) ;; Maximum coefficient for courses with no projects
            (ok u0)
          )
        )
      )
    (ok u0)
  )
)

(define-read-only (calculate-escape-velocity (developer principal))
  (match (map-get? developer-stats { developer: developer })
    stats
      (let
        (
          (projects (get total-projects stats))
          (hours (get total-hours stats))
        )
        (if (> hours u0)
          (ok (/ (* projects u100) hours))
          (ok u0)
        )
      )
    (ok u0)
  )
)

(define-read-only (get-global-tutorial-coefficient)
  (let
    (
      (total-c (var-get total-courses))
      (total-p (var-get total-projects))
    )
    (if (> total-p u0)
      (ok (/ (* total-c u100) total-p))
      (if (> total-c u0)
        (ok u999999)
        (ok u0)
      )
    )
  )
)

(define-read-only (is-in-tutorial-hell (developer principal))
  (let
    (
      (coefficient (unwrap! (calculate-tutorial-hell-coefficient developer) (ok false)))
    )
    (ok (> coefficient u300)) ;; 3:1 ratio or higher
  )
)

;; Private functions
(define-private (is-course-owner (course-id uint) (caller principal))
  (match (map-get? course-records { course-id: course-id })
    course (is-eq (get developer course) caller)
    false
  )
)

;; Public functions
(define-public (register-course
  (course-name (string-ascii 200))
  (platform (string-ascii 50))
  (time-invested-hours uint)
  (projects-built uint)
)
  (let
    (
      (new-course-id (+ (var-get course-id-nonce) u1))
      (dev-count (get-developer-course-count tx-sender))
      (current-block burn-block-height)
      (current-stats (default-to
        {
          total-courses: u0,
          total-projects: u0,
          total-hours: u0,
          breakthroughs: u0,
          last-updated: u0
        }
        (map-get? developer-stats { developer: tx-sender })
      ))
    )
    (asserts! (> (len course-name) u0) err-invalid-input)
    (asserts! (> (len platform) u0) err-invalid-input)
    
    ;; Create course record
    (map-set course-records
      { course-id: new-course-id }
      {
        developer: tx-sender,
        course-name: course-name,
        platform: platform,
        completion-date: current-block,
        time-invested-hours: time-invested-hours,
        projects-built: projects-built,
        implementation-status: (if (> projects-built u0) status-completed status-not-started),
        practical-value-rating: u0,
        breakthrough-moment: false,
        notes: "",
        created-at: current-block
      }
    )
    
    ;; Update developer mapping
    (map-set developer-courses
      { developer: tx-sender, index: dev-count }
      { course-id: new-course-id }
    )
    
    ;; Update counters
    (map-set developer-course-count
      { developer: tx-sender }
      { count: (+ dev-count u1) }
    )
    
    ;; Update developer stats
    (map-set developer-stats
      { developer: tx-sender }
      {
        total-courses: (+ (get total-courses current-stats) u1),
        total-projects: (+ (get total-projects current-stats) projects-built),
        total-hours: (+ (get total-hours current-stats) time-invested-hours),
        breakthroughs: (get breakthroughs current-stats),
        last-updated: current-block
      }
    )
    
    (var-set course-id-nonce new-course-id)
    (var-set total-courses (+ (var-get total-courses) u1))
    (var-set total-projects (+ (var-get total-projects) projects-built))
    (var-set total-hours-in-tutorials (+ (var-get total-hours-in-tutorials) time-invested-hours))
    
    (ok new-course-id)
  )
)

(define-public (update-projects (course-id uint) (new-project-count uint))
  (let
    (
      (course (unwrap! (map-get? course-records { course-id: course-id }) err-not-found))
      (old-projects (get projects-built course))
      (project-diff (if (> new-project-count old-projects)
                      (- new-project-count old-projects)
                      u0))
      (developer (get developer course))
      (dev-stats (unwrap! (map-get? developer-stats { developer: developer }) err-not-found))
    )
    (asserts! (is-course-owner course-id tx-sender) err-unauthorized)
    
    ;; Update course record
    (map-set course-records
      { course-id: course-id }
      (merge course { 
        projects-built: new-project-count,
        implementation-status: (if (> new-project-count u0) status-completed status-not-started)
      })
    )
    
    ;; Update developer stats
    (map-set developer-stats
      { developer: developer }
      (merge dev-stats {
        total-projects: (+ (get total-projects dev-stats) project-diff),
        last-updated: burn-block-height
      })
    )
    
    ;; Update global counter
    (var-set total-projects (+ (var-get total-projects) project-diff))
    
    (ok true)
  )
)

(define-public (mark-breakthrough (course-id uint))
  (let
    (
      (course (unwrap! (map-get? course-records { course-id: course-id }) err-not-found))
      (developer (get developer course))
      (dev-stats (unwrap! (map-get? developer-stats { developer: developer }) err-not-found))
    )
    (asserts! (is-course-owner course-id tx-sender) err-unauthorized)
    (asserts! (not (get breakthrough-moment course)) err-already-exists)
    
    ;; Update course record
    (map-set course-records
      { course-id: course-id }
      (merge course { breakthrough-moment: true })
    )
    
    ;; Update developer stats
    (map-set developer-stats
      { developer: developer }
      (merge dev-stats {
        breakthroughs: (+ (get breakthroughs dev-stats) u1),
        last-updated: burn-block-height
      })
    )
    
    (ok true)
  )
)

(define-public (update-practical-value-rating (course-id uint) (rating uint))
  (let
    (
      (course (unwrap! (map-get? course-records { course-id: course-id }) err-not-found))
    )
    (asserts! (is-course-owner course-id tx-sender) err-unauthorized)
    (asserts! (<= rating u10) err-invalid-input)
    
    (map-set course-records
      { course-id: course-id }
      (merge course { practical-value-rating: rating })
    )
    
    (ok true)
  )
)

(define-public (add-course-notes (course-id uint) (notes (string-ascii 500)))
  (let
    (
      (course (unwrap! (map-get? course-records { course-id: course-id }) err-not-found))
    )
    (asserts! (is-course-owner course-id tx-sender) err-unauthorized)
    (asserts! (> (len notes) u0) err-invalid-input)
    
    (map-set course-records
      { course-id: course-id }
      (merge course { notes: notes })
    )
    
    (ok true)
  )
)

(define-public (update-implementation-status (course-id uint) (new-status uint))
  (let
    (
      (course (unwrap! (map-get? course-records { course-id: course-id }) err-not-found))
    )
    (asserts! (is-course-owner course-id tx-sender) err-unauthorized)
    (asserts! (or (is-eq new-status status-not-started)
                  (is-eq new-status status-in-progress)
                  (is-eq new-status status-completed)
                  (is-eq new-status status-abandoned)) err-invalid-input)
    
    (map-set course-records
      { course-id: course-id }
      (merge course { implementation-status: new-status })
    )
    
    (ok true)
  )
)

;; title: tutorial-hell-escape-velocity-calculator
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

