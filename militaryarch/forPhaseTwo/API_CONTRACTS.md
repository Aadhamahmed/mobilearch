# API Contracts — Digital Military Archive (Phase Two)

> **Purpose:** This document defines the exact request/response structure for every API endpoint required in Phase Two.

| Endpoint | Triggered by | When |
|----------|-------------|------|
| POST `/auth/login` | User action | On login screen submit |
| GET `/definition` | App (automatic) | After Admin logs in |
| GET `/definition/signatures/{id}/image` | App (automatic) | After definition is fetched |
| GET `/wared/documents` | App (automatic) | When Commander opens Wared inbox |
| GET `/wared/documents/{doc_id}/file` | App (automatic) | When Commander opens a Wared document |
| PATCH `/wared/documents/{doc_id}` | App (automatic) | When Commander saves distribution or annotation |
| GET `/sader/documents` | App (automatic) | When Commander opens Sader inbox |
| GET `/sader/documents/{doc_id}/file` | App (automatic) | When Commander opens a Sader document |
| PATCH `/sader/documents/{doc_id}/confirm` | App (automatic) | When Commander confirms or rejects a Sader document |


All requests (except login) must include:
```
Authorization: Bearer <token>
```

---

## Table of Contents

1. [POST /auth/login](#1-post-authlogin)
2. [GET /definition](#2-get-definition)
3. [GET /definition/signatures/{id}/image](#3-get-definitionsignaturesidimage)
4. [GET /wared/documents](#4-get-wareddocuments)
5. [GET /wared/documents/{doc_id}/file](#5-get-wareddocumentsdoc_idfile)
6. [PATCH /wared/documents/{doc_id}](#6-patch-wareddocumentsdoc_id)
7. [GET /sader/documents](#7-get-saderdocuments)
8. [GET /sader/documents/{doc_id}/file](#8-get-saderdocumentsdoc_idfile)
9. [PATCH /sader/documents/{doc_id}/confirm](#9-patch-saderdocumentsdoc_idconfirm)

---

## 1. POST /auth/login

**Purpose:** Authenticate a user.


### Request

```json
{
  "username": "string",
  "password": "string"
}
```

| Field      | Type   | Required | Description                |
|------------|--------|----------|----------------------------|
| `username` | string | Yes      | User's login name          |
| `password` | string | Yes      | User's plain-text password |

### Response (200 OK)

```json
{
  "success": true,
  "token": "string",
  "user": {
    "nid": "string",
    "display_name": "string",
    "username": "string",
    "rank_id": "string",
    "photo_path": "string",
    "job_name": "string",
    "role": 0,
    "biometric_login": 0,
    "unit_name": "string",
    "unit_logo_path": "string",
    "last_login": "string",
    "branch_code": "string",
    "mgr_level": "string"
  }
}
```

| Field             | Type    | Description                                             |
|-------------------|---------|---------------------------------------------------------|
| `nid`             | string  | National ID of the user                                 |
| `display_name`    | string  | Full name shown in UI                                   |
| `username`        | string  | Login username                                          |
| `rank_id`         | string  | Rank code (matches `ranks` table)                       |
| `photo_path`      | string  | Filename of user photo (stored locally)                 |
| `job_name`        | string  | Job title                                               |
| `role`            | integer | **1** = Admin, **2** = Office, **3** = Commander        |
| `biometric_login` | integer | `0` = disabled, `1` = enabled                          |
| `unit_name`       | string  | Name of the military unit                               |
| `unit_logo_path`  | string  | Filename of unit logo (stored locally)                  |
| `last_login`      | string  | Date string of last login (e.g. `"23/05/2025"`)        |
| `branch_code`     | string  | Commander's branch code (null for Admin/Office)         |
| `mgr_level`       | string  | `"1"` = Manager (مدير), `"2"` = Deputy (نائب)          |

### Response (401 Unauthorized)

```json
{
  "success": false,
  "message": "Invalid username or password"
}
```

---

## 2. GET /definition

**Purpose:** Fetch the full definition/configuration file for the unit.

**Triggered by:** App automatically after Admin logs in.

### Request

No request body. Auth token required.

### Response (200 OK)

```json
{
  "USERINFO": {
    "NID": "string",
    "USER_NAME": "string",
    "USER_ACTIVATION": true,
    "BRANCH_NO": "string",
    "BRANCH_NAME": "string",
    "JOB_TYPE_NO": "string",
    "JOB_NAME": "string",
    "RANK_NO": "string",
    "RANK_NAME": "string",
    "OFF_NAME": "string",
    "MGR_LEVEL": "string"
  },
  "UNITINFO": {
    "HIA_UNIT_CODE": "string",
    "CALC_TNZ_UNIT_CODE": "string",
    "BRANCH_NO": "string",
    "BRANCH_NAME": "string"
  },
  "OFFICERS": [
    {
      "NID": "string",
      "OFF_NAME": "string",
      "RANK_NO": "string",
      "BRANCH_NO": "string",
      "BRANCH_NAME": "string",
      "IS_COMM": "false"
    }
  ],
  "BRANCHES": [
    {
      "BRANCH_NO": "string",
      "BRANCH_NAME": "string",
      "CIV_ID_CARD_NO": "string",
      "IS_MAIN_BRANCH": 0
    }
  ],
  "TOPLEVELS": [
    {
      "CIV_ID_CARD_NO": "string",
      "OFF_NAME": "string"
    }
  ],
  "SIGNATURES": [
    {
      "SIGNATURE_NAME": "string",
      "SIGNATURE_ID": 0
    }
  ],
  "TASHERAT": [
    {
      "DCSN_STMT_CODE": "string",
      "DCSN_STMT_NAME": "string"
    }
  ]
}
```

#### USERINFO Fields

| Field             | Type    | Description                                        |
|-------------------|---------|----------------------------------------------------|
| `NID`             | string  | Commander's national ID                            |
| `USER_NAME`       | string  | Commander's username                               |
| `USER_ACTIVATION` | boolean | Account active status                              |
| `BRANCH_NO`       | string  | Commander's branch code                            |
| `BRANCH_NAME`     | string  | Commander's branch name                            |
| `JOB_TYPE_NO`     | string  | Job type code                                      |
| `JOB_NAME`        | string  | Job title name                                     |
| `RANK_NO`         | string  | Rank code                                          |
| `RANK_NAME`       | string  | Rank display name                                  |
| `OFF_NAME`        | string  | Officer's full name                                |
| `MGR_LEVEL`       | string  | `"1"` = Manager (مدير), `"2"` = Deputy (نائب)     |

#### OFFICERS Array — Each Item

| Field         | Type   | Description                                           |
|---------------|--------|-------------------------------------------------------|
| `NID`         | string | Officer's national ID                                 |
| `OFF_NAME`    | string | Officer's full name                                   |
| `RANK_NO`     | string | Rank code (used to look up `rank_name` from ranks)    |
| `BRANCH_NO`   | string | Officer's branch code                                 |
| `BRANCH_NAME` | string | Officer's branch name                                 |
| `IS_COMM`     | string | `"true"` or `"false"` — whether officer is commander  |

#### BRANCHES Array — Each Item

| Field            | Type    | Description                                |
|------------------|---------|--------------------------------------------|
| `BRANCH_NO`      | string  | Branch code (unique)                       |
| `BRANCH_NAME`    | string  | Branch display name                        |
| `CIV_ID_CARD_NO` | string  | NID of the branch head officer             |
| `IS_MAIN_BRANCH` | integer | `0` = sub-branch, `1` = main branch        |

#### TOPLEVELS Array — Each Item

| Field            | Type   | Description                              |
|------------------|--------|------------------------------------------|
| `CIV_ID_CARD_NO` | string | NID of a top-level superior officer      |
| `OFF_NAME`       | string | Name of the top-level superior officer   |

#### SIGNATURES Array — Each Item

| Field            | Type    | Description                                                   |
|------------------|---------|---------------------------------------------------------------|
| `SIGNATURE_NAME` | string  | Display name of the signature (e.g. `"توقيع المدير"`)         |
| `SIGNATURE_ID`   | integer | ID used to fetch the image file via endpoint #3               |


#### TASHERAT Array — Each Item

| Field            | Type   | Description                      |
|------------------|--------|----------------------------------|
| `DCSN_STMT_CODE` | string | Decision statement code          |
| `DCSN_STMT_NAME` | string | Decision statement display text  |

---

## 3. GET /definition/signatures/{id}/image

**Purpose:** Download the actual image file of a signature.

**Triggered by:** App automatically after fetching the definition — once per signature.

**Replaces:** Admin's manual signature image file selection from device storage.

### Request

| Param | Location | Type    | Description                          |
|-------|----------|---------|--------------------------------------|
| `id`  | URL path | integer | The `SIGNATURE_ID` from endpoint #2  |

### Response (200 OK)

Raw binary image file (PNG or JPEG).

```
Content-Type: image/png
Body: <binary image data>
```

## 4. GET /wared/documents

**Purpose:** Fetch all incoming (Wared) documents for this unit.

**Triggered by:** App automatically when Commander opens the Wared inbox — no Office user action required.


### Request

No request body. Auth token required.

Optional query parameters:

| Param       | Type   | Description                          |
|-------------|--------|--------------------------------------|
| `from_date` | string | Filter start date `"YYYY/MM/DD"`     |
| `to_date`   | string | Filter end date `"YYYY/MM/DD"`       |

### Response (200 OK)

```json
{
  "DOCS": [
    {
      "DOC_ID": "string",
      "DOC_NUMBER": "string",
      "DOC_TITLE": "string",
      "DOC_DATE": "string",
      "DOC_TIME": "string",
      "FROM_DEP_CODE": "string",
      "TO_DEP_CODE": "string",
      "FROM_DISRT_DEPT_CODE": "string",
      "SEC_CODE": "string",
      "PRIORITY_CODE": "string",
      "MANAGER_NOTES": "string",
      "DEPUTY_NOTES": "string",
      "MGRFLAG": "string",
      "FROMMGRFLAG": "string",
      "DEBUTYFLAG": "string",
      "FROMDEPUTYFLAG": "string",
      "DOC_IN_NO": "string",
      "ARC_FILE_CODE": "string"
    }
  ],
  "DEPNAMEACC": [
    {
      "FROM_DEP_CODE": "string",
      "DEP_NAME_ACC": "string"
    }
  ],
  "DISRTDEPTNAMES": [
    {
      "FROM_DISRT_DEPT_CODE": "string",
      "FROM_DISRT_DEPT_NAME": "string"
    }
  ],
  "DISTRIBUTIONSDOCS": [
    {
      "DOC_ID": "string",
      "PERSON_CODE_OPTIONAL": "string",
      "TO_DEP_CODE": "string",
      "DISTRIBUTION_NOTES": "string",
      "PLANNED_FINISH_DATE": "string",
      "PLANNED_FINISH_TIME": "string",
      "MAIN_FLAG": 1,
      "IS_MAIN_BRANCH": 0
    }
  ],
  "RELATEDDOCS": [
    {
      "DOC_ID": "string",
      "DOCNUM": "string",
      "DOC_TITLE": "string",
      "PARENT_DOC_ID": "string",
      "PARENTDOCNUM": "string",
      "DOC_DATE": "string"
    }
  ],
  "SUBS": [
    {
      "ARC_FILE_CODE": "string",
      "ARC_FILE_NAME": "string"
    }
  ],
  "TASHERAT": [
    {
      "DCSN_STMT_CODE": "string",
      "DCSN_STMT_NAME": "string"
    }
  ]
}
```

#### DOCS Array — Each Item

| Field                  | Type   | Description                                         |
|------------------------|--------|-----------------------------------------------------|
| `DOC_ID`               | string | Unique document identifier                          |
| `DOC_NUMBER`           | string | Human-readable document number                      |
| `DOC_TITLE`            | string | Document title                                      |
| `DOC_DATE`             | string | Document date `"YYYY/MM/DD"`                        |
| `DOC_TIME`             | string | Document time `"HH:MM:SS"`                          |
| `FROM_DEP_CODE`        | string | Sending department code                             |
| `TO_DEP_CODE`          | string | Receiving branch/unit code                          |
| `FROM_DISRT_DEPT_CODE` | string | Distributing department code                        |
| `SEC_CODE`             | string | Security classification code (e.g. `"1"` = سري)    |
| `PRIORITY_CODE`        | string | Priority code (e.g. `"1"` = عاجل)                  |
| `MANAGER_NOTES`        | string | Manager's annotation (تأشيرة المدير)               |
| `DEPUTY_NOTES`         | string | Deputy's annotation (تأشيرة النائب)                |
| `MGRFLAG`              | string | `"1"` if manager has acted on this document         |
| `FROMMGRFLAG`          | string | `"1"` if document originated from manager           |
| `DEBUTYFLAG`           | string | `"1"` if deputy has acted on this document          |
| `FROMDEPUTYFLAG`       | string | `"1"` if document originated from deputy            |
| `DOC_IN_NO`            | string | Internal incoming serial number                     |
| `ARC_FILE_CODE`        | string | Subject/file code (maps to `SUBS`)                  |

#### DEPNAMEACC Array — Each Item

| Field           | Type   | Description                      |
|-----------------|--------|----------------------------------|
| `FROM_DEP_CODE` | string | Sending department code          |
| `DEP_NAME_ACC`  | string | Sending department display name  |

#### DISRTDEPTNAMES Array — Each Item

| Field                  | Type   | Description                       |
|------------------------|--------|-----------------------------------|
| `FROM_DISRT_DEPT_CODE` | string | Distributor department code       |
| `FROM_DISRT_DEPT_NAME` | string | Distributor department name       |

#### DISTRIBUTIONSDOCS Array — Each Item

| Field                  | Type    | Description                                          |
|------------------------|---------|------------------------------------------------------|
| `DOC_ID`               | string  | Document this distribution belongs to                |
| `PERSON_CODE_OPTIONAL` | string  | NID of the officer (nullable)                        |
| `TO_DEP_CODE`          | string  | Branch code of the distribution target               |
| `DISTRIBUTION_NOTES`   | string  | Distribution instructions/notes                      |
| `PLANNED_FINISH_DATE`  | string  | Assignment deadline date `"YYYY-MM-DD"`              |
| `PLANNED_FINISH_TIME`  | string  | Assignment deadline time `"HH:MM:SS"`                |
| `MAIN_FLAG`            | integer | `1` = اساسي (primary), `0` = معلومية (for info)     |
| `IS_MAIN_BRANCH`       | integer | `1` = main branch, `0` = sub-branch                  |

#### RELATEDDOCS Array — Each Item

| Field           | Type   | Description                  |
|-----------------|--------|------------------------------|
| `DOC_ID`        | string | Related document ID          |
| `DOCNUM`        | string | Related document number      |
| `DOC_TITLE`     | string | Related document title       |
| `PARENT_DOC_ID` | string | Parent document ID           |
| `PARENTDOCNUM`  | string | Parent document number       |
| `DOC_DATE`      | string | Related document date        |

#### SUBS Array — Each Item

| Field           | Type   | Description        |
|-----------------|--------|--------------------|
| `ARC_FILE_CODE` | string | Subject/file code  |
| `ARC_FILE_NAME` | string | Subject name       |

---

## 5. GET /wared/documents/{doc_id}/file

**Purpose:** Download the PDF file for a specific Wared document.

**Triggered by:** App automatically when Commander opens a Wared document — no Office user action required.


### Request

| Param    | Location | Type   | Description  |
|----------|----------|--------|--------------|
| `doc_id` | URL path | string | The `DOC_ID` |

### Response (200 OK)

Raw binary PDF file.

```
Content-Type: application/pdf
Content-Disposition: attachment; filename="{doc_id}.pdf"
Body: <binary PDF data>
```
---

## 6. PATCH /wared/documents/{doc_id}

**Purpose:** Send the Commander's updates for a single Wared document (distributions, annotations, flags) directly to the backend.

**Triggered by:** App automatically when Commander saves distributions or annotations — no Office user action required.

**Replaces:** Office user's manual batch ZIP export. Now happens per-document in real time.

> **Key difference from offline mode:** In offline mode, all document updates are batched and exported together at the end. In online mode, this endpoint is called immediately and automatically every time the Commander saves changes on a single document.

### URL Parameter

| Param    | Location | Type   | Description         |
|----------|----------|--------|---------------------|
| `doc_id` | URL path | string | The `DOC_ID` to update |

### Request Body

```json
{
  "DOC_ID": "string",
  "FROM_DEP_CODE": "string",
  "MANAGER_NOTES": "string",
  "DEPUTY_NOTES": "string",
  "MGRFLAG": "string",
  "FROMMGRFLAG": "string",
  "FROMDEPUTYFLAG": "string",
  "DEBUTYFLAG": "string",
  "DOC_IN_NO": "string",
  "DISTRIBUTIONS": [
    {
      "DOC_ID": "string",
      "PERSON_CODE_OPTIONAL": "string",
      "TO_DEP_CODE": "string",
      "DISTRIBUTION_NOTES": "string",
      "PLANNED_FINISH_DATE": "string",
      "PLANNED_FINISH_TIME": "string",
      "MAIN_FLAG": 1,
      "USER_CREATION": "string",
      "USER_CREATION_DATE": "string",
      "FROM_DISRT_DEPT_CODE": "string",
      "DOC_STATUS": 3,
      "MGR_DIRSTRIBUTION_CONF": 1,
      "CALC_TNZ_UNIT_CODE": "string"
    }
  ],
  "TASHERAT": [
    {
      "DCSN_STMT_CODE": "string",
      "DCSN_STMT_NAME": "string"
    }
  ]
}
```

#### Root Fields

| Field            | Type   | Description                                          |
|------------------|--------|------------------------------------------------------|
| `DOC_ID`         | string | Document unique ID (same as URL param)               |
| `FROM_DEP_CODE`  | string | Sending department code                              |
| `MANAGER_NOTES`  | string | Manager's tasherat/annotation                        |
| `DEPUTY_NOTES`   | string | Deputy's tasherat/annotation                         |
| `MGRFLAG`        | string | `"1"` if manager signed/acted                        |
| `FROMMGRFLAG`    | string | `"1"` if document came from manager                  |
| `FROMDEPUTYFLAG` | string | `"1"` if document came from deputy                   |
| `DEBUTYFLAG`     | string | `"1"` if deputy signed/acted                         |
| `DOC_IN_NO`      | string | Internal incoming document serial number             |
| `DISTRIBUTIONS`  | array  | List of distribution records (see below)             |
| `TASHERAT`       | array  | Updated tasherat list for this document's unit       |

#### DISTRIBUTIONS Sub-Array — Each Item

| Field                    | Type    | Description                                          |
|--------------------------|---------|------------------------------------------------------|
| `DOC_ID`                 | string  | Parent document ID                                   |
| `PERSON_CODE_OPTIONAL`   | string  | Officer NID (empty string if branch-only)            |
| `TO_DEP_CODE`            | string  | Target branch code                                   |
| `DISTRIBUTION_NOTES`     | string  | Notes for the distribution recipient                 |
| `PLANNED_FINISH_DATE`    | string  | Deadline date `"YYYY-MM-DD"`                         |
| `PLANNED_FINISH_TIME`    | string  | Deadline time `"HH:MM:SS"`                           |
| `MAIN_FLAG`              | integer | `1` = اساسي (primary), `0` = معلومية (for info)     |
| `USER_CREATION`          | string  | NID of the Commander who created the distribution    |
| `USER_CREATION_DATE`     | string  | Datetime of distribution creation                    |
| `FROM_DISRT_DEPT_CODE`   | string  | Distributing department code                         |
| `DOC_STATUS`             | integer | Always `3` (distributed status)                      |
| `MGR_DIRSTRIBUTION_CONF` | integer | Always `1` (manager confirmed)                       |
| `CALC_TNZ_UNIT_CODE`     | string  | Unit code from `units` table                         |

### Response (200 OK)

```json
{
  "success": true,
  "message": "Document updated successfully"
}
```

### Response (400 Bad Request)

```json
{
  "success": false,
  "message": "string"
}
```

---

## 7. GET /sader/documents

**Purpose:** Fetch all outgoing (Sader) documents for this unit.

**Triggered by:** App automatically when Commander opens the Sader inbox — no Office user action required.


### Request

No request body. Auth token required.

Optional query parameters:

| Param       | Type   | Description                          |
|-------------|--------|--------------------------------------|
| `from_date` | string | Filter start date `"YYYY/MM/DD"`     |
| `to_date`   | string | Filter end date `"YYYY/MM/DD"`       |

### Response (200 OK)

```json
{
  "DOCS": [
    {
      "DOC_ID": "string",
      "DOC_NUMBER": "string",
      "DOC_TITLE": "string",
      "DOC_DATE": "string",
      "DOC_TIME": "string",
      "FROM_DEP_CODE": "string",
      "TO_DEP_CODE": "string",
      "SEC_CODE": 1,
      "PRIORITY_CODE": 1,
      "SENDERS": "string",
      "ARC_FILE_CODE": 1.0
    }
  ],
  "UNITS": [
    {
      "BRANCH_NO": "string",
      "BRANCH_NAME": "string"
    }
  ],
  "timeline": [
    {
      "DOC_ID": "string",
      "SENDER": "string",
      "SEND_DATE": "string",
      "SEND_TIME": "string",
      "RECEIVER": "string",
      "RECIEVE_DATE": "string",
      "RECIEVE_TIME": "string"
    }
  ],
  "RELATEDDOCS": [
    {
      "DOC_ID": "string",
      "DOCNUM": "string",
      "DOC_TITLE": "string",
      "PARENT_DOC_ID": "string",
      "PARENTDOCNUM": "string",
      "DOC_DATE": "string"
    }
  ],
  "SUBS": [
    {
      "ARC_FILE_CODE": 1.0,
      "ARC_FILE_NAME": "string"
    }
  ]
}
```

#### DOCS Array — Each Item

| Field           | Type   | Description                                                           |
|-----------------|--------|-----------------------------------------------------------------------|
| `DOC_ID`        | string | Unique document identifier                                            |
| `DOC_NUMBER`    | string | Human-readable document number                                        |
| `DOC_TITLE`     | string | Document title                                                        |
| `DOC_DATE`      | string | Document date `"YYYY/MM/DD"`                                          |
| `DOC_TIME`      | string | Document time `"HH:MM:SS"`                                            |
| `FROM_DEP_CODE` | string | Sending branch code (maps to `branches` table)                        |
| `TO_DEP_CODE`   | string | Receiving unit code(s). **Can be comma-separated** for multiple units |
| `SEC_CODE`      | number | Security classification code — **must be numeric** (app uses `.floor()`) |
| `PRIORITY_CODE` | number | Priority code — **must be numeric** (app uses `.floor()`)             |
| `SENDERS`       | string | Comma-separated NIDs. First = original sender, Last = most recent     |
| `ARC_FILE_CODE` | number | Subject/file code — **must be a float** (app uses `.floor()`)         |

#### UNITS Array — Each Item

| Field         | Type   | Description               |
|---------------|--------|---------------------------|
| `BRANCH_NO`   | string | Unit/branch code          |
| `BRANCH_NAME` | string | Unit/branch display name  |

#### timeline Array — Each Item

| Field          | Type   | Description                         |
|----------------|--------|-------------------------------------|
| `DOC_ID`       | string | Document ID this event belongs to   |
| `SENDER`       | string | Name or NID of the sender           |
| `SEND_DATE`    | string | Date the document was sent          |
| `SEND_TIME`    | string | Time the document was sent          |
| `RECEIVER`     | string | Name or NID of the receiver         |
| `RECIEVE_DATE` | string | Date the document was received      |
| `RECIEVE_TIME` | string | Time the document was received      |

#### RELATEDDOCS Array — Each Item

| Field           | Type   | Description              |
|-----------------|--------|--------------------------|
| `DOC_ID`        | string | Related document ID      |
| `DOCNUM`        | string | Related document number  |
| `DOC_TITLE`     | string | Related document title   |
| `PARENT_DOC_ID` | string | Parent document ID       |
| `PARENTDOCNUM`  | string | Parent document number   |
| `DOC_DATE`      | string | Related document date    |

---

## 8. GET /sader/documents/{doc_id}/file

**Purpose:** Download the PDF file for a specific Sader document.

**Triggered by:** App automatically when Commander opens a Sader document — no Office user action required.

### Request

| Param    | Location | Type   | Description  |
|----------|----------|--------|--------------|
| `doc_id` | URL path | string | The `DOC_ID` |


### Response (200 OK)

Raw binary PDF file.

```
Content-Type: application/pdf
Content-Disposition: attachment; filename="{doc_id}.pdf"
Body: <binary PDF data>


## 9. PATCH /sader/documents/{doc_id}/confirm

**Purpose:** Send the Commander's confirmation or rejection decision for a single Sader document directly to the backend.

**Triggered by:** App automatically when Commander confirms or rejects a Sader document — no Office user action required.

**Replaces:** Office user's manual batch Sader ZIP export. Now happens per-document in real time.

> **Key difference from offline mode:** In offline mode, all Sader confirmations are batched and exported together at the end. In online mode, this endpoint is called immediately and automatically the moment the Commander confirms or rejects a document.

### URL Parameter

| Param    | Location | Type   | Description            |
|----------|----------|--------|------------------------|
| `doc_id` | URL path | string | The `DOC_ID` to update |

### Request Body

```json
{
  "USER_NID": "string",
  "DOC_ID": "string",
  "DATE": "string",
  "TIME": "string",
  "IS_CONFIRMED": 1,
  "TOP_LEVEL": "string"
}
```

| Field          | Type    | Description                                                   |
|----------------|---------|---------------------------------------------------------------|
| `USER_NID`     | string  | NID of the logged-in Commander (role = 3)                     |
| `DOC_ID`       | string  | Document unique ID (same as URL param)                        |
| `DATE`         | string  | Date of the decision (ISO datetime string)                    |
| `TIME`         | string  | Time of the decision (ISO datetime string)                    |
| `IS_CONFIRMED` | integer | **1** = Approved (موافقة), **2** = Rejected (رفض)            |
| `TOP_LEVEL`    | string  | Name of the top-level officer who approved/rejected (or null) |

### Response (200 OK)

```json
{
  "success": true,
  "message": "Document confirmation saved successfully"
}
```

### Response (400 Bad Request)

```json
{
  "success": false,
  "message": "string"
}
```

---

## Summary Table

| # | Method | Endpoint                              | Triggered by          | Replaces                              |
|---|--------|---------------------------------------|-----------------------|---------------------------------------|
| 1 | POST   | `/auth/login`                         | User (login screen)   | Local SQLite login query              |
| 2 | GET    | `/definition`                         | App (automatic)       | Admin's manual JSON file import       |
| 3 | GET    | `/definition/signatures/{id}/image`   | App (automatic)       | Admin's manual signature image pick   |
| 4 | GET    | `/wared/documents`                    | App (automatic)       | Office's manual Wared ZIP import      |
| 5 | GET    | `/wared/documents/{doc_id}/file`      | App (automatic)       | Extracting nested PDF from ZIP        |
| 6 | PATCH  | `/wared/documents/{doc_id}`           | App (automatic)       | Office's manual Wared ZIP export      |
| 7 | GET    | `/sader/documents`                    | App (automatic)       | Office's manual Sader ZIP import      |
| 8 | GET    | `/sader/documents/{doc_id}/file`      | App (automatic)       | Extracting nested PDF from ZIP        |
| 9 | PATCH  | `/sader/documents/{doc_id}/confirm`   | App (automatic)       | Office's manual Sader ZIP export      |

---