;; VolunFi Volunteer Registry Contract
;; Manages volunteer registrations, organizations, and volunteer opportunities

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-data (err u104))
(define-constant err-insufficient-reputation (err u105))
(define-constant err-opportunity-closed (err u106))

;; Data Variables
(define-data-var volunteer-counter uint u0)
(define-data-var organization-counter uint u0)
(define-data-var opportunity-counter uint u0)
(define-data-var activity-counter uint u0)

;; Data Maps
(define-map volunteers
  { volunteer-id: uint }
  {
    address: principal,
    name: (string-ascii 100),
    email: (string-ascii 100),
    skills: (string-ascii 200),
    interests: (string-ascii 200),
    location: (string-ascii 100),
    joined-at: uint,
    total-hours: uint,
    reputation-score: uint,
    is-active: bool,
    verification-level: uint
  }
)

(define-map organizations
  { org-id: uint }
  {
    address: principal,
    name: (string-ascii 100),
    description: (string-ascii 500),
    category: (string-ascii 50),
    location: (string-ascii 100),
    website: (string-ascii 200),
    verified: bool,
    created-at: uint,
    total-volunteers: uint,
    reputation-score: uint
  }
)

(define-map volunteer-opportunities
  { opportunity-id: uint }
  {
    org-id: uint,
    title: (string-ascii 100),
    description: (string-ascii 500),
    category: (string-ascii 50),
    location: (string-ascii 100),
    required-skills: (string-ascii 200),
    hours-needed: uint,
    reward-rate: uint,
    start-date: uint,
    end-date: uint,
    max-volunteers: uint,
    current-volunteers: uint,
    status: (string-ascii 20),
    created-at: uint
  }
)

(define-map volunteer-activities
  { activity-id: uint }
  {
    volunteer-id: uint,
    opportunity-id: uint,
    hours-worked: uint,
    impact-description: (string-ascii 300),
    submitted-at: uint,
    verified-by: (optional principal),
    verified-at: (optional uint),
    reward-amount: uint,
    status: (string-ascii 20)
  }
)

(define-map volunteer-registrations
  { address: principal }
  { volunteer-id: uint }
)

(define-map organization-registrations
  { address: principal }
  { org-id: uint }
)

(define-map opportunity-applications
  { opportunity-id: uint, volunteer-id: uint }
  {
    applied-at: uint,
    status: (string-ascii 20),
    message: (string-ascii 300)
  }
)

;; Helper Functions
(define-private (is-volunteer-registered (address principal))
  (is-some (map-get? volunteer-registrations { address: address }))
)

(define-private (is-organization-registered (address principal))
  (is-some (map-get? organization-registrations { address: address }))
)

(define-private (get-volunteer-id (address principal))
  (get volunteer-id (unwrap! (map-get? volunteer-registrations { address: address }) u0))
)

(define-private (get-organization-id (address principal))
  (get org-id (unwrap! (map-get? organization-registrations { address: address }) u0))
)

(define-private (update-volunteer-hours (volunteer-id uint) (hours uint))
  (match (map-get? volunteers { volunteer-id: volunteer-id })
    volunteer-data
    (begin
      (map-set volunteers
        { volunteer-id: volunteer-id }
        (merge volunteer-data {
          total-hours: (+ (get total-hours volunteer-data) hours),
          reputation-score: (+ (get reputation-score volunteer-data) (/ hours u2))
        })
      )
      true
    )
    false
  )
)

;; Public Functions

;; Register as Volunteer
(define-public (register-volunteer
  (name (string-ascii 100))
  (email (string-ascii 100))
  (skills (string-ascii 200))
  (interests (string-ascii 200))
  (location (string-ascii 100))
)
  (let
    (
      (volunteer-id (+ (var-get volunteer-counter) u1))
      (caller tx-sender)
    )
    (asserts! (not (is-volunteer-registered caller)) err-already-exists)
    
    (map-set volunteers
      { volunteer-id: volunteer-id }
      {
        address: caller,
        name: name,
        email: email,
        skills: skills,
        interests: interests,
        location: location,
        joined-at: stacks-block-height,
        total-hours: u0,
        reputation-score: u10,
        is-active: true,
        verification-level: u1
      }
    )
    
    (map-set volunteer-registrations
      { address: caller }
      { volunteer-id: volunteer-id }
    )
    
    (var-set volunteer-counter volunteer-id)
    (ok volunteer-id)
  )
)

;; Register Organization
(define-public (register-organization
  (name (string-ascii 100))
  (description (string-ascii 500))
  (category (string-ascii 50))
  (location (string-ascii 100))
  (website (string-ascii 200))
)
  (let
    (
      (org-id (+ (var-get organization-counter) u1))
      (caller tx-sender)
    )
    (asserts! (not (is-organization-registered caller)) err-already-exists)
    
    (map-set organizations
      { org-id: org-id }
      {
        address: caller,
        name: name,
        description: description,
        category: category,
        location: location,
        website: website,
        verified: false,
        created-at: stacks-block-height,
        total-volunteers: u0,
        reputation-score: u50
      }
    )
    
    (map-set organization-registrations
      { address: caller }
      { org-id: org-id }
    )
    
    (var-set organization-counter org-id)
    (ok org-id)
  )
)

;; Create Volunteer Opportunity
(define-public (create-opportunity
  (title (string-ascii 100))
  (description (string-ascii 500))
  (category (string-ascii 50))
  (location (string-ascii 100))
  (required-skills (string-ascii 200))
  (hours-needed uint)
  (reward-rate uint)
  (start-date uint)
  (end-date uint)
  (max-volunteers uint)
)
  (let
    (
      (opportunity-id (+ (var-get opportunity-counter) u1))
      (caller tx-sender)
      (org-id (get-organization-id caller))
    )
    (asserts! (is-organization-registered caller) err-unauthorized)
    (asserts! (> end-date start-date) err-invalid-data)
    (asserts! (> max-volunteers u0) err-invalid-data)
    
    (map-set volunteer-opportunities
      { opportunity-id: opportunity-id }
      {
        org-id: org-id,
        title: title,
        description: description,
        category: category,
        location: location,
        required-skills: required-skills,
        hours-needed: hours-needed,
        reward-rate: reward-rate,
        start-date: start-date,
        end-date: end-date,
        max-volunteers: max-volunteers,
        current-volunteers: u0,
        status: "open",
        created-at: stacks-block-height
      }
    )
    
    (var-set opportunity-counter opportunity-id)
    (ok opportunity-id)
  )
)

;; Apply for Volunteer Opportunity
(define-public (apply-for-opportunity
  (opportunity-id uint)
  (message (string-ascii 300))
)
  (let
    (
      (caller tx-sender)
      (volunteer-id (get-volunteer-id caller))
    )
    (asserts! (is-volunteer-registered caller) err-unauthorized)
    (asserts! (is-some (map-get? volunteer-opportunities { opportunity-id: opportunity-id })) err-not-found)
    (asserts! (is-none (map-get? opportunity-applications { opportunity-id: opportunity-id, volunteer-id: volunteer-id })) err-already-exists)
    
    (map-set opportunity-applications
      { opportunity-id: opportunity-id, volunteer-id: volunteer-id }
      {
        applied-at: stacks-block-height,
        status: "pending",
        message: message
      }
    )
    
    (ok true)
  )
)

;; Submit Volunteer Activity
(define-public (submit-activity
  (opportunity-id uint)
  (hours-worked uint)
  (impact-description (string-ascii 300))
)
  (let
    (
      (activity-id (+ (var-get activity-counter) u1))
      (caller tx-sender)
      (volunteer-id (get-volunteer-id caller))
    )
    (asserts! (is-volunteer-registered caller) err-unauthorized)
    (asserts! (is-some (map-get? volunteer-opportunities { opportunity-id: opportunity-id })) err-not-found)
    (asserts! (> hours-worked u0) err-invalid-data)
    
    (map-set volunteer-activities
      { activity-id: activity-id }
      {
        volunteer-id: volunteer-id,
        opportunity-id: opportunity-id,
        hours-worked: hours-worked,
        impact-description: impact-description,
        submitted-at: stacks-block-height,
        verified-by: none,
        verified-at: none,
        reward-amount: u0,
        status: "submitted"
      }
    )
    
    (var-set activity-counter activity-id)
    (ok activity-id)
  )
)

;; Verify Volunteer Activity (Organization only)
(define-public (verify-activity
  (activity-id uint)
  (reward-amount uint)
)
  (let
    (
      (caller tx-sender)
      (org-id (get-organization-id caller))
    )
    (asserts! (is-organization-registered caller) err-unauthorized)
    
    (match (map-get? volunteer-activities { activity-id: activity-id })
      activity-data
      (match (map-get? volunteer-opportunities { opportunity-id: (get opportunity-id activity-data) })
        opportunity-data
        (if (is-eq (get org-id opportunity-data) org-id)
          (begin
            (map-set volunteer-activities
              { activity-id: activity-id }
              (merge activity-data {
                verified-by: (some caller),
                verified-at: (some stacks-block-height),
                reward-amount: reward-amount,
                status: "verified"
              })
            )
            (update-volunteer-hours (get volunteer-id activity-data) (get hours-worked activity-data))
            (ok true)
          )
          err-unauthorized
        )
        err-not-found
      )
      err-not-found
    )
  )
)

;; Update Volunteer Profile
(define-public (update-volunteer-profile
  (name (string-ascii 100))
  (skills (string-ascii 200))
  (interests (string-ascii 200))
  (location (string-ascii 100))
)
  (let
    (
      (caller tx-sender)
      (volunteer-id (get-volunteer-id caller))
    )
    (asserts! (is-volunteer-registered caller) err-unauthorized)
    
    (match (map-get? volunteers { volunteer-id: volunteer-id })
      volunteer-data
      (begin
        (map-set volunteers
          { volunteer-id: volunteer-id }
          (merge volunteer-data {
            name: name,
            skills: skills,
            interests: interests,
            location: location
          })
        )
        (ok true)
      )
      err-not-found
    )
  )
)

;; Verify Organization (Contract Owner Only)
(define-public (verify-organization (org-id uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (match (map-get? organizations { org-id: org-id })
      org-data
      (begin
        (map-set organizations
          { org-id: org-id }
          (merge org-data { verified: true })
        )
        (ok true)
      )
      err-not-found
    )
  )
)

;; Read-Only Functions

;; Get Volunteer Information
(define-read-only (get-volunteer-info (volunteer-id uint))
  (map-get? volunteers { volunteer-id: volunteer-id })
)

;; Get Organization Information
(define-read-only (get-organization-info (org-id uint))
  (map-get? organizations { org-id: org-id })
)

;; Get Volunteer Opportunity
(define-read-only (get-opportunity-info (opportunity-id uint))
  (map-get? volunteer-opportunities { opportunity-id: opportunity-id })
)

;; Get Volunteer Activity
(define-read-only (get-activity-info (activity-id uint))
  (map-get? volunteer-activities { activity-id: activity-id })
)

;; Get Volunteer ID by Address
(define-read-only (get-volunteer-id-by-address (address principal))
  (map-get? volunteer-registrations { address: address })
)

;; Get Organization ID by Address
(define-read-only (get-organization-id-by-address (address principal))
  (map-get? organization-registrations { address: address })
)

;; Get Application Status
(define-read-only (get-application-status (opportunity-id uint) (volunteer-id uint))
  (map-get? opportunity-applications { opportunity-id: opportunity-id, volunteer-id: volunteer-id })
)

;; Get Total Counts
(define-read-only (get-total-volunteers)
  (var-get volunteer-counter)
)

(define-read-only (get-total-organizations)
  (var-get organization-counter)
)

(define-read-only (get-total-opportunities)
  (var-get opportunity-counter)
)

(define-read-only (get-total-activities)
  (var-get activity-counter)
)

