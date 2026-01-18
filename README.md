# ArbitratorScore Smart Contract

## Overview

ArbitratorScore is a reputation oracle system built for blockchain arbitration. The contract tracks and maintains reputation scores for arbitrators based on their dispute resolution performance, precedent consistency, and party satisfaction across multiple arbitration cases.

## Purpose

This smart contract enables a trustless reputation system for arbitrators in blockchain-based dispute resolution. It provides transparency and accountability by tracking key performance metrics that help parties select qualified arbitrators and maintain high standards in decentralized arbitration.

## Key Features

- **Multi-Dimensional Scoring**: Tracks three core metrics for each arbitrator:
  - Impartiality Score (40% weight)
  - Precedent Consistency Score (30% weight)
  - Satisfaction Score (30% weight)

- **Case Management**: Complete lifecycle tracking of arbitration cases from creation through resolution

- **Precedent Tracking**: References similar past cases to measure consistency in arbitrator decisions

- **Party-Based Ratings**: Allows involved parties to rate arbitrators on satisfaction and impartiality after case resolution

- **Access Control**: Role-based permissions for contract owner and authorized evaluators

- **Arbitrator Profiles**: Comprehensive statistics including total cases, resolved cases, and activity status

## Contract Architecture

### Data Structures

**Arbitrators Map**
Stores complete profiles for registered arbitrators including registration timestamp, case counts, individual scores, weighted overall score, and activity status.

**Cases Map**
Contains full case information including parties involved, arbitrator assignment, case type, precedent references, creation and resolution timestamps, and outcomes.

**Case Ratings Map**
Records satisfaction and impartiality ratings submitted by parties for resolved cases.

**Precedent Outcomes Map**
Tracks frequency of different outcomes for each case type to establish precedent patterns.

**Authorized Evaluators Map**
Maintains list of principals authorized to create cases and manage the system.

**Has Rated Map**
Prevents duplicate ratings by tracking which parties have already rated specific cases.

### Scoring System

**Score Scales**
- Individual scores range from 0 to 100
- Ratings submitted by parties use a 1 to 5 scale
- Ratings are converted to the 0-100 scale using the formula: (rating - 1) × 25

**Overall Score Calculation**
The weighted average formula combines the three core metrics:
```
Overall Score = (Impartiality × 40 + Consistency × 30 + Satisfaction × 30) / 100
```

**Score Updates**
- Impartiality and satisfaction scores update as running averages with each new rating
- Precedent consistency adjusts by ±5 points based on alignment with referenced cases
- All new arbitrators start with neutral scores of 50

## Core Functions

### Registration and Authorization

**register-arbitrator**
Registers a new arbitrator in the system with default neutral scores. Can be called by the contract owner or the arbitrator themselves.

**authorize-evaluator**
Grants case creation and management permissions to a specified principal. Owner-only function.

**revoke-evaluator**
Removes evaluator authorization from a principal. Owner-only function.

### Case Lifecycle

**create-case**
Initiates a new arbitration case with specified parties, arbitrator, case type, and optional precedent reference. Requires authorization as owner or evaluator.

Parameters:
- arbitrator: Principal assigned to resolve the dispute
- party-a: First party involved in the dispute
- party-b: Second party involved in the dispute
- case-type: Category or type of dispute (max 50 characters)
- precedent-ref: Optional reference to similar past case ID

**resolve-case**
Marks a case as resolved with a specified outcome. Updates precedent tracking and consistency scores. Can be called by the contract owner, authorized evaluators, or the assigned arbitrator.

Accepted outcomes: "party-a", "party-b", "split", "dismissed"

**rate-case**
Allows parties involved in a resolved case to submit satisfaction and impartiality ratings. Each party can only rate once per case. Updates the arbitrator's scores using running averages.

Parameters:
- case-id: ID of the resolved case
- satisfaction-rating: Rating from 1-5 on overall satisfaction
- impartiality-rating: Rating from 1-5 on perceived impartiality

### Arbitrator Management

**deactivate-arbitrator**
Sets an arbitrator's status to inactive. Can be called by the contract owner or the arbitrator themselves.

**reactivate-arbitrator**
Restores an arbitrator's status to active. Can be called by the contract owner or the arbitrator themselves.

## Read-Only Functions

**get-arbitrator**
Returns complete profile data for a specified arbitrator.

**get-arbitrator-score**
Returns only the overall weighted score for an arbitrator.

**get-arbitrator-detailed-scores**
Returns all four score components: impartiality, precedent consistency, satisfaction, and overall.

**get-case**
Retrieves full details for a specific case by ID.

**get-case-rating**
Returns the rating submitted by a specific party for a specific case.

**has-party-rated**
Checks whether a party has already submitted a rating for a case.

**get-total-arbitrators**
Returns the total count of registered arbitrators.

**get-total-cases**
Returns the total count of created cases.

**get-current-case-id**
Returns the current case ID counter value.

**is-evaluator-authorized**
Checks if a principal has evaluator authorization.

**get-precedent-count**
Returns the number of times a specific outcome has occurred for a given case type.

**is-arbitrator-active**
Checks if an arbitrator is currently active.

**get-contract-owner**
Returns the principal address of the contract owner.

## Error Codes

- `u100` ERR-NOT-AUTHORIZED: Caller lacks permission for the operation
- `u101` ERR-ARBITRATOR-NOT-FOUND: Specified arbitrator is not registered
- `u102` ERR-CASE-NOT-FOUND: Specified case ID does not exist
- `u103` ERR-CASE-ALREADY-EXISTS: Case ID already in use
- `u104` ERR-CASE-NOT-RESOLVED: Operation requires resolved case
- `u105` ERR-CASE-ALREADY-RESOLVED: Case has already been resolved
- `u106` ERR-INVALID-RATING: Rating outside valid 1-5 range
- `u107` ERR-ALREADY-RATED: Party has already rated this case
- `u108` ERR-NOT-PARTY: Caller is not a party to the case
- `u109` ERR-ARBITRATOR-ALREADY-EXISTS: Arbitrator already registered
- `u110` ERR-INVALID-PRECEDENT: Referenced precedent case does not exist

## Usage Example Flow

1. **Setup**: Contract owner authorizes evaluators who will manage cases
2. **Registration**: Arbitrators register themselves or are registered by the owner
3. **Case Creation**: Evaluator creates a case, assigning parties and an arbitrator
4. **Resolution**: Arbitrator or evaluator resolves the case with an outcome
5. **Rating**: Both parties submit ratings for satisfaction and impartiality
6. **Score Update**: Arbitrator's reputation scores automatically update based on ratings and precedent consistency

## Security Considerations

**Access Control**
The contract implements role-based access control with three permission levels: contract owner (full control), authorized evaluators (case management), and registered parties (rating submission).

**Rating Integrity**
Each party can only rate a case once, preventing score manipulation through repeated ratings. Only parties directly involved in a case can submit ratings.

**Score Manipulation Prevention**
Running averages prevent single ratings from drastically altering established scores. Precedent consistency adjusts gradually with a maximum change of 5 points per case.

## Integration Guidelines

**Arbitrator Selection**
Integrate `get-arbitrator-detailed-scores` to display comprehensive metrics when parties select arbitrators.

**Case Tracking**
Use `get-case` to monitor case status and retrieve complete case history.

**Reputation Dashboard**
Query multiple arbitrators using `get-arbitrator` to build comparison interfaces.

**Precedent Analysis**
Utilize `get-precedent-count` to analyze outcome patterns for different case types.

## Contract Version

Version 1.0.0

## Technical Details

**Language**: Clarity (Stacks blockchain)

**Storage**: On-chain data maps with indexed access

**Block Height**: Uses Stacks block height for timestamps

**Scalability**: Designed for high-volume arbitration with efficient data structures