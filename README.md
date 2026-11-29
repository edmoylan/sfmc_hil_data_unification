# sfmc_hil_data_unification

SQL query activities used in Salesforce Marketing Cloud (SFMC) to unify HIL consumer data into a single customer view, build brand email audiences and reporting on top of it, and reshape the legacy data into the CIAM (cidaas) format.

| Phase | What | Status | Folder |
|---|---|---|---|
| **1** | PDS (legacy consumer data) → Unified PDS | ✅ Built and running | [`pds/`](pds/) |
| **2** | Unified PDS → CIAM (cidaas) format (`LEGACY_*` DEs), then **CIAM identity resolution**: legacy and CIAM consumers merged by email into `UNIFIED_*` DEs, CIAM audiences and reporting | 🚧 Built in SFMC, **not yet healthy**. `CIAM_Legacy_Data` is paused, its last run errored, and the `LEGACY_address` fix is awaiting deploy. `CIAM_IdentityResolution` is paused (last run completed). Consumers without an email need [`CIAM_MatchKeys_v2`](ciam/01_identity_resolution/CIAM_MatchKeys_v2.sql) (C19). See [`ciam/README.md`](ciam/README.md). | [`ciam/`](ciam/) |

Queries used by both phases (OneTrust consent, email suppression) live in [`shared/`](shared/).

---

## Why unification is needed

The original PDS data extensions (`PDS_Consumer`, `PDS_Communication`, `PDS_Consent_Event`, etc.) were **not unified**. The same person can appear under several `Consumer_Key`s, for example once per source system or sign-up. Without unification, one person can be counted several times, receive duplicate sends, or have their consent and engagement split across records.

Phase 1 resolves those duplicates into a single **`Unified_Consumer_Key`** per person and rebuilds every PDS table keyed on it (the `PDS_Unified_*` tables). Everything downstream (audiences and reporting) reads only from the unified tables.

---

## Repository layout

```
pds/                                  Phase 1 – PDS unification
  01_identity_resolution/             Match records and assign Unified_Consumer_Keys
  02_unified_tables/                  Rebuild each PDS table on the unified key
  03_brand_audiences/
    a_with_optouts/                   Per-brand audience incl. opt-outs
    b_optin_with_bounces/             … filtered to OneTrust opt-ins
    c_final_audience/                 … minus bounces / suppressions (sendable)
  04_reporting/                       Volume reporting by brand, campaign, affinity
shared/
  onetrust_consent/                   Latest OneTrust consent record per user, per brand
  suppression/                        Global email exclusion list (WebPower, OneTrust, SFMC)
ciam/                                 Phase 2
  01_profile/                         CIAM_Legacy_Data step 1: LEGACY_profile
  02_interactions/                    CIAM_Legacy_Data step 2: LEGACY_interaction_<brand> (×6)
  03_address_and_extended_profile/    CIAM_Legacy_Data step 3: LEGACY_address, LEGACY_extended_profile
  01_identity_resolution/             CIAM_IdentityResolution steps 1–8 (runs after CIAM_Legacy_Data)
  04_unified/                         CIAM_IdentityResolution steps 9–10: UNIFIED_profile, UNIFIED_interaction_*
  05_brand_audiences/                 CIAM_IdentityResolution steps 12–14 (a/b/c stages, HNK/BM/Coors)
  06_reporting/                       CIAM_IdentityResolution steps 15–19: Records_CIAM_*
```

File names match the SFMC **query activity names** exactly. Some activities write to a target data extension (DE) with a different name; these are listed under [Naming gotchas](#naming-gotchas).

---

## Phase 1: PDS → Unified PDS

Everything runs in the SFMC automation **`PDS_IdentityResolution`** (18 steps, all SQL query activities, scheduled daily).

### Steps 1–8: identity resolution (`pds/01_identity_resolution/`)

Records are matched on **lower-cased email address** (`PDS_Communication.Communication_Address`).

| Step | Query | Action | What it does |
|---|---|---|---|
| 1 | `PDS_MatchKeys` | Overwrite | One row per consumer/email: `Consumer_Key` → `LOWER(email)` as `Match_Key`. |
| 2 | `PDS_InitialIdentity` | Overwrite | Self-joins on `Match_Key`. Each consumer's `group_id` is the lowest `Consumer_Key` that shares any of its emails. |
| 3 | `PDS_MergedIdentities` | Overwrite | Follows one more hop (`group_id` of the `group_id`) to merge chained groups into a final `computed_group`. |
| 4 | `PDS_DistinctGroups` | Overwrite | Distinct list of `computed_group`s. |
| 5 | `PDS_GroupMapping` | Overwrite | Looks up any **existing** `unified_consumer_key` (and its date) already assigned to a group's members in `PDS_IdentityLink`. |
| 6 | `PDS_AllGroups` | Overwrite | Every group gets a key: it reuses the existing key or generates a new `NEWID()` GUID. |
| 7 | `PDS_IdentityLink_Intermediate` | Overwrite | Re-maps already-linked consumers to their group's current unified key. |
| 8 | `PDS_IdentityLink` | **Update** | Final `Consumer_Key` → `Unified_Consumer_Key` mapping: intermediate rows plus newly seen consumers. |

**Key stability:** `PDS_IdentityLink` is the persistent output and uses *Update*, not Overwrite. Steps 5–6 read it back, so a person keeps the same `Unified_Consumer_Key` across daily runs, and new GUIDs are only created for genuinely new groups.

### Step 9: unified tables (`pds/02_unified_tables/`)

Each query joins a source PDS table to `PDS_IdentityLink` and outputs the `Unified_Consumer_Key` **as `Consumer_Key`**. All use Overwrite and write to DEs in `System/PDS/Unified_PDS`.

| Query | Source | Rows per unified consumer | Survivorship / notes |
|---|---|---|---|
| `PDS_Unified_Consumer` | `PDS_Consumer` | 1 | Prefers a record with `First_Name`, then the most recently modified. |
| `PDS_Unified_Consumer_Address` | `PDS_Consumer_Address` | 1 | Prefers a postcode, then non-`OTR372` source, then city/region, then most recent. Rows with an empty address are excluded. |
| `PDS_Unified_Communication_Email` | `PDS_Communication` | 1 | Lower-cases the email and adds a SHA-256 `Communication_Value_Hash`. Keeps the most recently created. |
| `PDS_Unified_Communication_Phone` | `PDS_Communication` | 1 | Strips `( ) - + space * = "` from the number and adds a SHA-256 hash. Keeps the most recently modified. |
| `PDS_Unified_Consent_Event` | `PDS_Consent_Event` | all | Re-keyed only. For source `OTR372`, a deterministic `Consent_Event_Key` is generated (SHA-256 of consumer, channel, purpose, sub-level, status and date). |
| `PDS_Unified_Affinity` | `PDS_Affinity_Key` | all | Re-keyed only. |
| `PDS_Unified_Website_Engagament` | `PDS_Website_Engagament` | all | Re-keyed only. Note: does **not** output `Load_Date`, which phase 2 reads (see [ciam concern C4](ciam/README.md#concerns)). |

#### `PDS_Unified_Consumer_Address` survivorship

Phase 2's `LEGACY_address` inherits this logic directly, so its behaviour matters beyond phase 1.

Rows with all of `Address_Line_1`, `Address_Line_2`, `Postal_Code`, `City` and `Region_Code` NULL are excluded first. Then, **per unified consumer, exactly one address is kept** (`ROW_NUMBER() … WHERE Rank = 1`), ranked by:

1. Has a postcode (`Postal_Code IS NOT NULL`)
2. Source is not `OTR372` (`Source <> 'OTR372'`)
3. Has a city or region (`City IS NOT NULL OR Region_Code IS NOT NULL`)
4. Most recent `COALESCE(Record_Modified_Date, Record_Created_Date)`, descending

Limitations (documented only; the query is unchanged):

- **NULL sources rank the same as `OTR372`.** `Source <> 'OTR372'` is not true when `Source` is NULL, so the CASE falls into the "is OTR372" branch.
- ⚠️ **"Most recent" sorts alphabetically.** `Record_Created_Date` / `Record_Modified_Date` are stored as **text**, so it is only correct if the dates are ISO (`yyyy-mm-dd…`). With formats like `dd/mm/yyyy`, `31/01/2020` sorts after `01/12/2025`. **Check the actual format in the PDS DEs.**
- **Empty strings count as populated.** `IS NOT NULL` treats `''` as having a value, so an address with `Postal_Code = ''` beats one with a real city but NULL postcode, and an all-blank row isn't excluded.
- **Full ties have no final tie-breaker.** Two addresses equal on every criterion (including the same date) can swap between runs, so a consumer's address can flip back and forth. Suggested fix: add `Geographical_Location_Key` as the last `ORDER BY` item.
- **Completeness beats recency.** An old address with a postcode wins over a newer one without, even if the consumer has moved.

### Step 10: OneTrust consent (`shared/onetrust_consent/`)

`OT_IRELAND_PROD_TABLE_<BRAND>_Transformed` takes the raw OneTrust export DEs (`OT Integration/V2`) and keeps the **latest consent record per `user_id`** (by `consent_date`, where `option_id` is populated). The output goes to `OT Integration/Transformed`. There is one query per brand, plus `IRELANDMARKETING` for global Ireland marketing consent.

These depend only on OneTrust, not on PDS, so phase 2 can reuse them.

### Steps 11–14: brand email audiences (`pds/03_brand_audiences/`)

Each brand is built in three stages:

| Step | Stage | Query pattern | Logic |
|---|---|---|---|
| 11 | a | `PDS_<Brand>_Email_FullAudience_WithOptOuts` | Unified email + phone + first name (no consent filtering at this stage; opt-in is applied in stage b). Restricted to consumers with website engagement for the brand's `Brand_Code` and records their first interaction date. Heineken also gets Music / Sports / Branding interest flags from `PDS_Unified_Affinity`. The audience `Consumer_Key` is the **email hash**; `Unified_Consumer_Key` is kept alongside. |
| 12 | b | `<Brand>_Email_FullAudience_OptIn_WithBounces` | Inner-joins to OneTrust: the email must be `CONFIRMED` in **both** the IRELANDMARKETING (global) and brand `_Transformed` tables. |
| 13 | – | `HIL_WebPower_ExclusionList` (`shared/suppression/`) | Union of all suppressions: WebPower global opt-outs, spam complaints and bounces; OneTrust global opt-outs and rejects; SFMC Bounce, Complaints, Unsubscribes, held subscribers and tracking audits; and WebPower engagement unsubscribes, spam and bounces. Uses Update. |
| 14 | c | `<Brand>_Email_FullAudience` | Stage b minus anything on the exclusion list. **This is the sendable audience.** |

| Brand | Prefix | Brand_Code | OneTrust table |
|---|---|---|---|
| Heineken | `HNK` | B0001 | `HEINEKEN` |
| Birra Moretti | `BM` | B0235 | `BIRRAMORETTI` |
| Coors | `Coors` | B0286 | `COORS` |
| Orchard Thieves | `OT` | B3632 | `ORCHARDTHIEVES` |
| Madri | `Madri` | B5669 | `MADRI` |
| Beamish | `Beamish` | B0534 | `BEAMISH` |

### Steps 15–18: reporting (`pds/04_reporting/`)

Several queries write into each reporting DE with **Update**, and each adds a volume column for one funnel stage:

| Target DE | Queries (in step order) | Columns |
|---|---|---|
| `Records_ByBrand` | `Records_ByBrand`, `_WithBounces`, `_OptIn` | `Volume_All`, `Volume_OptIn_WithBounces`, `Volume_OptIn` per brand |
| `Records_ByCampaign` | `Records_ByCampaign`, `_WithBounces`, `_OptIn`, `_WithBounces_New` | Volumes per `Campaign_Key` × `Brand_Code`. `_New` (step 18) counts each consumer only against their **first** campaign per brand. |
| `HNKRecords_ByAffinity` | `HNKRecords_ByAffinity`, `_OptIn_WithBounces`, `_OptIn` | Heineken Music / Sports / Branding volumes for 2026 and pre-2026 |

The stages map to audience DEs as follows: *All* = stage a, *OptIn_WithBounces* = stage b, *OptIn* = stage c (final).

---

## Naming gotchas

- **Activity name ≠ target DE.** The `PDS_<Brand>_Email_FullAudience_WithOptOuts` activities write to `<Brand>_Email_FullAudience_WithOptOuts` (no `PDS_` prefix), and downstream queries read that name.
  - `PDS_Madri_Email_FullAudience_WithOptOut` has no trailing "s", but its DE does.
  - The activities named `PDS_Unified_Affinities` and `PDS_Unified_Website_Engagement` in SFMC write to `PDS_Unified_Affinity` and `PDS_Unified_Website_Engagament`. The files here are named after the DEs.
- **"Engagament"** is misspelled in both the source and unified DE names. It is kept as-is because the queries must match the real DE names.
- **SFMC folders are inconsistent.** HNK and Madri audience activities sit in the root `Query` folder, while the other brands are in `Query/PDS`. The structure in this repo is what to aim for.

## Known issues / limitations

- **`Consent_Status` is no longer populated.** The `_WithOptOuts` queries no longer join `PDS_Global_EmailConsent` / `PDS_Brand_EmailConsent_*`. Stage b and c queries still select `Consent_Status`, so the field must stay on the target DEs; it will just be empty.
- **Email-only matching.** Phone numbers and names are not used to link records.
- **Transitive merge depth.** Step 3 resolves one extra hop. Long chains of records linked through different emails (A–B via one email, B–C via another, C–D…) may not fully collapse into one group in a single run.
- **One email per unified consumer.** `PDS_Unified_Communication_Email` keeps only the most recent address, so other addresses for the same person are not carried into audiences.
- `PDS_Unified_Consumer` uses a `RIGHT JOIN`, so every linked consumer gets a row even if the `PDS_Consumer` fields are empty.

---

## Phase 2: Unified PDS → CIAM (cidaas) format

**Full documentation: [`ciam/README.md`](ciam/README.md)**, covering field mappings, the join key, affinity handling, consent, fixes, concerns and open questions.

Legacy data is **not migrated 1:1 into CIAM**. It stays in SFMC, and new CIAM data lands in separate DEs. Phase 2 reshapes the `PDS_Unified_*` tables into the CIAM DE structure (`LEGACY_profile`, `LEGACY_interaction_<brand>`, `LEGACY_address`, `LEGACY_extended_profile`). A unified view can then be built by joining legacy and CIAM DEs in SQL.

This runs in the automation `CIAM_Legacy_Data` (3 steps, 9 queries), which reads phase 1's output.

A second automation, **`CIAM_IdentityResolution`** (19 steps, 30 queries), then runs the same identity-resolution algorithm as phase 1 across `LEGACY_profile` **and** the CIAM `profile` DE:

- Records are matched on email, and each person gets a new `unified_consumer_id` in the cross-source link table `CIAM_IdentityLink`.
- From that it builds `UNIFIED_profile` and `UNIFIED_interaction_<brand>`, the CIAM brand audiences (Heineken, Birra Moretti, Coors) and `Records_CIAM_*` reporting.
- See [Identity resolution](ciam/README.md#identity-resolution) for the step table, match keys, key stability and DE reference.

### Phase 2 design questions: what the SQL settles

| Question (as originally posed) | Answer |
|---|---|
| Resolve CIAM identities into the **same** `Unified_Consumer_Key` space as PDS, or a separate one? | **Settled: neither. A cross-source link table with a new key space.** `CIAM_IdentityLink` maps PDS unified keys (legacy) and cidaas `sub`s (CIAM) to a newly generated `unified_consumer_id`. `PDS_IdentityLink` is left untouched. |
| Which match keys: email only, or also cidaas `sub` and phone? | **Settled: email only.** Email is the consumer: unique and never changing. A group is therefore at most one legacy and one CIAM record. The deployed `CIAM_MatchKeys` uses the raw email and doesn't handle missing or blank emails. The proposed `CIAM_MatchKeys_v2` normalises emails and gives each consumer without one their own identity ([C19](ciam/README.md#concerns)). Phone and cidaas `sub` aren't used. |
| Survivorship between PDS and CIAM attributes when both exist | **Settled (profile level): the CIAM record wins the whole row**, then the most recent `updated_time`. Legacy values aren't used to fill gaps ([C21](ciam/README.md#concerns)). Interactions from both sources are kept. |
| Does `shared/` need CIAM-specific additions? | **Answered: not so far.** CIAM audiences reuse the OneTrust `_Transformed` tables and `HIL_WebPower_ExclusionList` unchanged, joined on normalised email. No consent is reshaped into the CIAM format ([C2](ciam/README.md#concerns)), and `Consent_Status` is never filled ([C28](ciam/README.md#concerns)). |
