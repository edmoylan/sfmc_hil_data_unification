# Phase 2: Unified PDS → CIAM (cidaas) format

This phase reshapes the unified PDS data from [phase 1](../pds/) into the **CIAM (cidaas) data extension structure** (the `LEGACY_*` DEs). Legacy consumers can then sit alongside new CIAM consumers in SFMC and be queried the same way.

- [Background](#background)
- [Automation and run order](#automation-and-run-order)
- [Field mappings](#field-mappings)
- [Join key: legacy ↔ CIAM](#join-key-legacy--ciam)
- [Affinity / interests](#affinity--interests)
- [Consent and suppression](#consent-and-suppression)
- [Fixes applied](#fixes-applied)
- [Known issues](#known-issues)
- [Concerns](#concerns)
- [Open questions](#open-questions)

---

## Background

- **Legacy data is not migrated 1:1 into CIAM.** CIAM (JSON / non-relational) and PDS (relational) are structurally different, so legacy data stays in SFMC data extensions.
- **New CIAM data lands in separate DEs** after cutoff.
- **The unified view is built in SQL** by joining legacy and CIAM DEs inside SFMC, rather than merging the underlying data.
- The `LEGACY_*` DEs use the **same field names and shapes as the CIAM DEs**, so those joins and unions line up column for column.
- **Cutoff happens in two steps:** PDS ingestion is switched off per source, then Irish data in PDS is purged. After the purge, these SFMC DEs are the only copy of legacy data (see [Concerns](#concerns)).

---

## Automation and run order

| | |
|---|---|
| Automation | **`CIAM_Legacy_Data`** (9 SQL query activities in 3 steps) |
| Query folder | `Query/CIAM/Legacy Data` |
| DE folder | `CIAM Integration/Legacy Data` |
| Schedule | Daily, **currently paused**. The last run shown **errored** (see [Known issues](#known-issues)). |
| Depends on | `PDS_IdentityResolution` (phase 1), which must finish first because every query reads `PDS_Unified_*` |

Each activity writes to a DE with the **same name as the activity**; none are named differently.

| Step | Folder | Query activity → target DE | Data action | Target DE primary key | Source |
|---|---|---|---|---|---|
| 1 | [`01_profile/`](01_profile/) | `LEGACY_profile` | **Overwrite** | `consumer_id` | `PDS_Unified_Communication_Email` ⟕ `PDS_Unified_Consumer` ⟕ `PDS_Unified_Communication_Phone` |
| 2 | [`02_interactions/`](02_interactions/) | `LEGACY_interaction_heineken` | Update | `interaction_id` | `PDS_Unified_Website_Engagament` ⟕ `PDS_Campaign` ⟕ `PDS_Unified_Affinity` |
| 2 | | `LEGACY_interaction_birramoretti` | Update | `interaction_id` | 〃 |
| 2 | | `LEGACY_interaction_coors` | Update | `interaction_id` | 〃 |
| 2 | | `LEGACY_interaction_orchardthieves` | Update | `interaction_id` | 〃 |
| 2 | | `LEGACY_interaction_madri` | Update | `interaction_id` | 〃 |
| 2 | | `LEGACY_interaction_beamish` | Update | `interaction_id` | 〃 |
| 3 | [`03_address_and_extended_profile/`](03_address_and_extended_profile/) | `LEGACY_address` | Update | `address_id` | `PDS_Unified_Consumer_Address` |
| 3 | | `LEGACY_extended_profile` | Update | `consumer_id` | `PDS_Unified_Consumer` |

⟕ = LEFT JOIN. Step 2's activities run in parallel, as do step 3's.

---

## Field mappings

`Consumer_Key` in every `PDS_Unified_*` table is the **PDS `Unified_Consumer_Key`** (see [Join key](#join-key-legacy--ciam)). Fields marked **—** are CIAM fields that **no query populates**.

### `LEGACY_profile` (PK `consumer_id`, Overwrite)

One row per unified consumer **with an email**. The base table is `PDS_Unified_Communication_Email`, so consumers with only a phone number are dropped.

| PDS_Unified_* source | CIAM target | Transformation |
|---|---|---|
| `Communication_Email.Consumer_Key` | `consumer_id` | Rename. This is the PDS unified key, not a cidaas ID. |
| `Record_Created_Date` / `Record_Modified_Date` from Email **and** Consumer | `created_time` | `LEAST()` of the four dates (NULLs → `'9999-12-31'` sentinel, then sentinel → NULL). Compared **as text**; see [survivorship caveats](../README.md#pds_unified_consumer_address-survivorship). |
| same four dates | `updated_time` | `GREATEST()` of the four dates (NULLs → `'1900-01-01'` sentinel → NULL). Same text-comparison caveat. |
| `Consumer.First_Name` | `given_name` | Rename |
| `Consumer.Last_Name` | `family_name` | Rename |
| `Consumer.Middle_Name` | `middle_name` | Rename |
| `Communication_Email.Communication_Address` | `email` | Already **lower-cased** in phase 1. Not trimmed. The SHA-256 `Communication_Value_Hash` is **not** carried over. |
| `Communication_Email.Is_Verified` | `email_verified` (Boolean) | Passed through; PDS value format unverified |
| `Communication_Phone.Communication_Number` | `mobile_number` | Already stripped of `( ) - + space * = "` in phase 1. **No `+` / country code normalisation.** |
| `Communication_Phone.Is_Verified` | `mobile_number_verified` (Boolean) | Passed through |
| `Consumer.Birthdate` | `birthdate` (Date) | Passed through |
| `Communication_Email.Source` | `source` | PDS source code (e.g. `OTR372`), not a CIAM source value |
| — | `locale` | **Not populated** |
| — | `one_trust_token` | **Not populated** |

### `LEGACY_interaction_<brand>` (PK `interaction_id`, Update)

One row per website engagement for the brand. All six queries are identical except for the three hard-coded values below.

| PDS_Unified_* source | CIAM target | Transformation |
|---|---|---|
| `Website_Engagement.Website_Engagement_Key` | `interaction_id` | Rename |
| `Website_Engagement.Consumer_Key` | `consumer_id` | Rename (PDS unified key) |
| — (hard-coded) | `brand` | `'heineken'`, `'birramoretti'`, `'coors'`, `'orchard thieves'` (with a space), `'madri'`, `'beamish'` |
| — (hard-coded) | `opco` | `'ie01'` |
| — (hard-coded / CASE) | `campaign` | Hard-coded per brand: `'moretti_experience'`, `'coors'`, `'orchard thieves'`, `'madri'`, `'beamish'`. **Heineken:** `CASE WHEN LOWER(Campaign_Name) LIKE '%greenlight%' THEN 'greenlight' ELSE 'uncapped' END`. |
| `Website_Engagement.Brand_Code` | *(filter only)* | `B0001` Heineken · `B0235` Birra Moretti · `B0286` Coors · `B3632` Orchard Thieves · `B5669` Madri · `B0534` Beamish |
| `Website_Engagement.Record_Created_Date` | `interaction_time` (Date) | Rename |
| `Website_Engagement.Load_Date` | `created_time` (Date) | ⚠️ **`Load_Date` is not output by the phase 1 `PDS_Unified_Website_Engagament` query**, so this is NULL or errors. See [Concerns](#concerns). |
| `PDS_Campaign.Campaign_Name` | `data_sub_campaign` | Joined on `Campaign_Key` |
| `Website_Engagement.Webpage_Url` | `data_webpage_url` | Rename (DE field is 255 chars) |
| `Website_Engagement.Source` | `data_source` | Rename |
| `Unified_Affinity.Affinity_Category` | `data_interests` | `STRING_AGG(Affinity_Category, CHAR(59))` over a `SELECT DISTINCT Engagement_Key, Affinity_Category` subquery, joined on `Engagement_Key` = this engagement. See [Affinity](#affinity--interests). |
| — | `data_start_date`, `data_end_date`, `data_event_name`, `data_event_location`, `data_event_date`, `data_submission_id`, `data_submission_time`, `external_id` | **Not populated** |

These PDS fields are dropped entirely: `Website_Engagement_Type`, `Domain_Name`, `Page_Name`, `Referral_Url`, `Social_Event_Key`, `Line_Extension_Code`.

### `LEGACY_address` (PK `address_id`, Update)

One row per unified consumer. The query inherits the [survivorship logic of `PDS_Unified_Consumer_Address`](../README.md#pds_unified_consumer_address-survivorship).

| PDS_Unified_* source | CIAM target | Transformation |
|---|---|---|
| `Consumer_Key` | `address_id` | `CAST(HASHBYTES('MD5', 'addr:' + Consumer_Key) AS UNIQUEIDENTIFIER)`, a deterministic ID (see [Fixes](#fixes-applied)) |
| `Consumer_Key` | `consumer_id` | Rename |
| — (hard-coded) | `type` | `'default'` |
| `Address_Line_1` | `address_line_1` | Rename |
| `Address_Line_2` | `address_line_2` | Rename |
| `Postal_Code` | `postal_code` | Rename |
| `City` | `city` | Rename |
| `Region_Code` | `state` | Rename |
| `Country_Code` | `country` | `CASE WHEN 'IE' THEN 'Ireland' ELSE Country_Code END`. **Only Ireland is converted**; every other country stays an ISO code. |
| — | `district` | **Not populated** |

### `LEGACY_extended_profile` (PK `consumer_id`, Update)

| PDS_Unified_* source | CIAM target | Transformation |
|---|---|---|
| `Consumer.Consumer_Key` | `consumer_id` | Rename; rows with NULL `Gender` are excluded |
| `Consumer.Gender` | `gender` | Passed through; no mapping to CIAM gender values |
| — | `legal_age` | **Not populated** |

---

## Join key: legacy ↔ CIAM

**`consumer_id` in every `LEGACY_*` DE is the PDS `Unified_Consumer_Key`** from `PDS_IdentityLink`. It is a GUID generated by `NEWID()` in phase 1 (`PDS_AllGroups`) and kept stable across runs. **It is not a cidaas `sub` / user ID.**

Nothing in this SQL maps PDS unified keys to cidaas IDs. As things stand:

- `consumer_id` values from legacy and CIAM DEs live in **separate ID spaces**. A cidaas `sub` is also a UUID, so the two look identical but never match. Joining legacy to CIAM on `consumer_id` silently returns nothing.
- The only shared attribute is **email** (`LEGACY_profile.email`, lower-cased). Mobile number could be a second key once formats are aligned.
- A legacy consumer who later registers in CIAM will exist **twice**: once under the PDS key and once under their cidaas `sub`.
- Phase 1 audiences use yet another key: their `Consumer_Key` column is the **SHA-256 hash of the email**, with `Unified_Consumer_Key` alongside.

Whether a crosswalk (PDS unified key ↔ cidaas `sub`) will exist, and who builds it, is an [open question](#open-questions).

---

## Affinity / interests

| | PDS (legacy) | CIAM |
|---|---|---|
| Structure | Structured rows in `PDS_Unified_Affinity`: `Affinity_Category`, `Affinity_Subcategory`, `Affinity_Value`, `Affinity_Score`, linked to an engagement via `Engagement_Key` | A single **semicolon-separated string** in the interaction payload |
| In `LEGACY_interaction_*` | `data_interests` = `STRING_AGG` of the **distinct `Affinity_Category`** values for that engagement, joined with `;` (`CHAR(59)`) | `data_interests` |

What is lost or unclear:

- **Only the category is kept.** Subcategory, value and score are dropped.
- **Only affinities linked to a website engagement are kept** (`Affinity.Engagement_Key = Website_Engagement_Key`). Affinities with no matching engagement don't appear in any `LEGACY_*` DE.
- **Order within the string is not deterministic** (`STRING_AGG` has no `WITHIN GROUP (ORDER BY …)`).
- **`interests_sub` / `interests_value`**: these planned custom fields for more granular affinity data **do not exist** in any `LEGACY_*` DE, and no query populates them. They need a CIAM data dictionary attribute plus a matching SFMC field and mapping. Once they exist, `Affinity_Subcategory` / `Affinity_Value` could fill them the same way `data_interests` is built.
- Heineken's Music / Sports / Branding segments ([phase 1](../pds/03_brand_audiences/)) depend on affinity data, so this directly affects Heineken segmentation.

---

## Consent and suppression

**No consent data is converted into the CIAM format.** `CIAM_Legacy_Data` has no consent query, there is no `LEGACY_consent` DE, and `LEGACY_profile.one_trust_token` is empty.

What a legacy ↔ CIAM audience can use today:

| Source | Folder | Join key to `LEGACY_*` | Notes |
|---|---|---|---|
| `OT_IRELAND_PROD_TABLE_<BRAND>_Transformed` | [`shared/onetrust_consent/`](../shared/onetrust_consent/) | `identifier` = `LEGACY_profile.email` | Latest OneTrust consent per user per brand, plus `IRELANDMARKETING` (global). Reusable as-is. |
| `HIL_WebPower_ExclusionList` | [`shared/suppression/`](../shared/suppression/) | `EmailAddress` = `LEGACY_profile.email` | Global opt-outs, bounces, complaints. Reusable as-is. |
| `PDS_Unified_Consent_Event` | [`pds/02_unified_tables/`](../pds/02_unified_tables/) | `Consumer_Key` = `consumer_id` | Full PDS consent history with date and source, **not reshaped to CIAM** |

**CIAM-specific:** nothing yet. Brand values differ between systems: PDS `Brand_Code` (`B0001`), `LEGACY_*.brand` (`heineken`) and OneTrust table names (`HEINEKEN`). Any consent join needs an explicit brand mapping.

---

## Fixes applied

### 1. `LEGACY_address`: duplicate rows on every run

**Problem:**
- `address_id` is the DE's primary key and the data action is **Update**, but the query generated it with `NEWID()`.
- Every run therefore produced new random IDs, nothing matched an existing row, and every address was **inserted again**.
- The DE grew to **208,162 rows against 108,090** in `PDS_Unified_Consumer_Address`, and later runs timed out.

**Fix:** the `address_id` line now builds the ID from `Consumer_Key`:

```sql
CAST(HASHBYTES('MD5', 'addr:' + Consumer_Key) AS UNIQUEIDENTIFIER) AS address_id,
```

The rest of the query is unchanged. One address per consumer is intended, because `PDS_Unified_Consumer_Address` is keyed on `Consumer_Key` and already picks the best address per person. The same consumer always gets the same `address_id`, so Update now updates rows in place.

> ⚠️ **Not yet deployed.** At the time of the screenshots, the live SFMC activity still used `NEWID()`. Paste the fixed SQL into the activity before running.

**One-off cleanup** (after deploying):
1. **Clear** `LEGACY_address` (delete all rows in Contact Builder) to remove the ~100k duplicates.
2. **Run** `LEGACY_address` (or the automation).
3. **Confirm** the row count equals `PDS_Unified_Consumer_Address`.
4. **Run again** and confirm the count **stays the same**. A growing count means duplication is still happening.

### 2. Check for the same pattern elsewhere

I checked every query in `ciam/` for `NEWID()`, `GETDATE()`, `RAND()`, `ROW_NUMBER()` or other random or time-based values feeding a primary-key field under Update or Append. **No other instance was found.**

| DE | Primary key | Comes from |
|---|---|---|
| `LEGACY_interaction_*` | `interaction_id` | `Website_Engagement_Key` |
| `LEGACY_extended_profile` | `consumer_id` | `Consumer_Key` |
| `LEGACY_profile` | `consumer_id` | `Consumer_Key` (Overwrite anyway) |

All three are deterministic, so no further fixes were needed. A related but different risk, duplicate `interaction_id`s from a one-to-many join, is listed under [Concerns](#concerns).

---

## Known issues

- **The automation is paused and its last run errored.** The `LEGACY_*` DEs were last modified **18–22 Sep 2026**, so they are stale relative to phase 1.
  - `LEGACY_interaction_beamish` (created 4 Nov) has **0 rows**.
  - `LEGACY_extended_profile` has **0 rows**, even though its query is in step 3.
  - Likely causes, each covered under [Concerns](#concerns): the `LEGACY_address` timeout (fixed here), the missing `Load_Date`, 255-character truncation, and duplicate campaign keys.
- **Interaction row counts exceed the source.** The five populated interaction DEs total ~795k rows, against ~403k in `PDS_Unified_Website_Engagament` (snapshots from different dates). Update never deletes, so rows for engagement keys that have since changed or been removed in PDS stay behind. This needs reconciling.
- **`LEGACY_profile` count (223,994) doesn't match its current source** (`PDS_Unified_Communication_Email`: 223,914). It matches `PDS_Unified_Consumer` instead, which suggests the DE was last filled by an earlier version of the query.
- `TOP 100000000` / `TOP 10000000` with `ORDER BY` serve no purpose for a query activity, apart from allowing the `ORDER BY`. They are harmless.

---

## Concerns

These are risks of data loss, wrong audiences, consent / GDPR problems, or broken legacy ↔ CIAM joins. They are kept separate from the known issues above.

| # | Priority | File(s) | Concern | Why it matters | Recommended fix |
|---|---|---|---|---|---|
| C1 | 🔴 High | `01_profile/LEGACY_profile.sql` (and phase 1 `PDS_Unified_*`, all Overwrite) | **Overwrite can silently wipe legacy profiles at PDS cutoff** | `LEGACY_profile` is Overwrite, fed by `PDS_Unified_*`, which are also Overwrite. If the PDS source DEs are emptied or partly loaded during cutoff or purge, the next runs **replace every legacy profile with nothing**. After the purge there is no copy to recover from. | Before cutoff, take a validated **frozen snapshot** of all `LEGACY_*` DEs. Then stop both automations, or add an SFMC **Verification** activity that halts the automation when source row counts drop below a threshold. |
| C2 | 🔴 High | All of `ciam/` | **Consent is not carried into the CIAM format** | Legacy profiles exist in CIAM shape with **no consent, consent date, consent source or `one_trust_token`**. An audience built from `LEGACY_profile` alone, the obvious way to "use legacy data like CIAM data", would ignore opt-outs. That is a GDPR / ePrivacy risk. | Add a `LEGACY_consent` query from `PDS_Unified_Consent_Event`. Keep the channel, purpose, status, **date and source**, and map brand codes explicitly. Until then, document that every legacy audience **must** join OneTrust `_Transformed` and `HIL_WebPower_ExclusionList`. |
| C3 | 🔴 High | `02_interactions/*`, `03_address_and_extended_profile/*` (Update) | **Deletions never propagate (GDPR erasure)** | Update DEs only insert or update rows, never delete. Consumers erased in PDS, or merged into another unified key, keep their interactions, addresses and gender in `LEGACY_*` indefinitely. After the PDS purge, SFMC is the only copy and has **no erasure process**. The extra ~390k interaction rows suggest stale rows are already there. | Define an erasure process for legacy DEs, e.g. a deletion-request DE plus periodic rebuilds. Consider Overwrite (guarded per C1) instead of Update for these DEs, so each run reflects the source exactly. Reconcile the current interaction counts. |
| C4 | 🔴 High | `02_interactions/*` and phase 1 `pds/02_unified_tables/PDS_Unified_Website_Engagament.sql` | **`created_time` reads `Load_Date`, which the unified table doesn't output** | Either `created_time` is always NULL, or the query fails with an invalid-column error, which would stop the step. It is a possible contributor to the errored run. | Add `w.Load_Date` to the phase 1 `PDS_Unified_Website_Engagament` query (and DE). Alternatively, map `created_time` from a field that exists. |
| C5 | 🟠 Medium | `LEGACY_*` `consumer_id`; no crosswalk | **Legacy and CIAM IDs can't be joined** | `consumer_id` is the PDS unified GUID and the CIAM DEs presumably use the cidaas `sub`. Both are UUIDs, so a join on `consumer_id` returns nothing without any error. People in both systems appear twice (wrong counts, duplicate sends). | Build a crosswalk DE (PDS unified key ↔ cidaas `sub`) on normalised email, and phone once aligned. Consider an `id_source` column so the two ID spaces can't be confused. |
| C6 | 🟠 Medium | `01_profile/LEGACY_profile.sql` | **Email and phone formats may not match CIAM** | Legacy email is lower-cased but **not trimmed**, and no hash is carried; CIAM casing and normalisation are unknown. Legacy mobile has `+` stripped and no country code (e.g. `087xxxxxxx` vs `+35387xxxxxxx`). Mismatches break the only practical join key and duplicate people across systems. | Compare on `LOWER(LTRIM(RTRIM(email)))` on **both** sides. Normalise mobile to E.164 in `LEGACY_profile`. Confirm the CIAM formats. |
| C7 | 🟠 Medium | `02_interactions/LEGACY_interaction_heineken.sql` | **Heineken interactions without a campaign are labelled `uncapped`** | `LOWER(NULL) LIKE '%greenlight%'` is not true, so engagements with no campaign, or a campaign that isn't Greenlight, fall into `ELSE 'uncapped'`. Uncapped audiences and counts get inflated. | Add `WHEN ca.Campaign_Name IS NULL THEN NULL` (or an explicit list of Uncapped campaign names) before the `ELSE`. |
| C8 | 🟠 Medium | `02_interactions/*` | **Possible duplicate `interaction_id` from a one-to-many join** | If `PDS_Campaign` has more than one row per `Campaign_Key` (with different names), the `GROUP BY ca.Campaign_Name` produces several rows with the same `interaction_id`. That causes a primary-key violation, so the query errors. | Join to a de-duplicated campaign subquery (`SELECT Campaign_Key, MAX(Campaign_Name) … GROUP BY Campaign_Key`). |
| C9 | 🟠 Medium | `02_interactions/*` | **255-character fields can make the query fail** | `data_interests` (`STRING_AGG`) and `data_webpage_url` are 255-character DE fields. Long URLs or many categories make the query fail with "String or binary data would be truncated", which stops the step. | Widen the fields (e.g. 4000) or wrap the values in `LEFT(…, 255)`. |
| C10 | 🟠 Medium | `02_interactions/*` | **Affinity detail is lost** | Only `Affinity_Category` is kept, and only for affinities linked to a website engagement. Subcategory, value and score are dropped, and `interests_sub` / `interests_value` don't exist yet. This weakens Heineken interest segmentation (a stated priority). | Add `interests_sub` / `interests_value` fields and aggregate `Affinity_Subcategory` / `Affinity_Value` the same way. Decide how to handle affinities with no engagement. |
| C11 | 🟠 Medium | All `ciam/` hard-coded brand values; consent sources | **Brand values are inconsistent** | `'orchard thieves'` has a space but `'birramoretti'` doesn't. PDS uses `B0xxx` codes and OneTrust uses `HEINEKEN` / `ORCHARDTHIEVES` table names. Joins to CIAM brand values or consent by brand can silently miss rows. | Confirm the CIAM brand vocabulary, use it consistently, and keep a brand mapping table (PDS code ↔ CIAM brand ↔ OneTrust table). |
| C12 | 🟠 Medium | `01_profile/LEGACY_profile.sql`, `LEGACY_interaction_*` | **Dates are compared and converted as text** | `LEAST` / `GREATEST` against `'9999-12-31'` / `'1900-01-01'` sentinels only give the right answer if the PDS dates are ISO (`yyyy-mm-dd`). Writing non-ISO text into Date fields can fail or be misread (dd/mm vs mm/dd). | Check the PDS date format. If it isn't ISO, `CONVERT(date, …, <style>)` explicitly before comparing or writing. |
| C13 | 🟡 Low | `03_address_and_extended_profile/LEGACY_address.sql` | **Country format is inconsistent** | Only `'IE'` becomes `'Ireland'`; everything else stays an ISO code (`'GB'`, `'US'`, …). Mixed formats break country filters and joins with CIAM addresses. | Use one format, whichever CIAM expects (probably ISO alpha-2, in which case drop the CASE), with a full mapping if names are needed. |
| C14 | 🟡 Low | All `ciam/` | **CIAM fields the legacy data can't fill** | `locale`, `one_trust_token`, `legal_age`, `district`, and the interaction `data_event_*`, `data_submission_*`, `data_start/end_date` and `external_id` fields are always empty for legacy rows. Segments that filter on them (e.g. `legal_age`) silently exclude every legacy consumer. | Document these as "CIAM-only" fields for segment builders. Derive what's possible: `legal_age` from `birthdate`, `locale` from `Language_Code` / `Country_Code`. |
| C15 | 🟡 Low | `01_profile/LEGACY_profile.sql` | **Consumers without email are dropped from the profile but not from child DEs** | Profile is driven from the email table (~80 consumers with no email), but their interactions and addresses are still loaded, leaving orphan child rows with no profile. | Drive from `PDS_Unified_Consumer`, or filter child queries to consumers present in `LEGACY_profile`. |
| C16 | 🟡 Low | `03_address_and_extended_profile/LEGACY_address.sql` | **`address_id` depends on `Consumer_Key`'s data type** | `HASHBYTES` gives different results for `varchar` and `nvarchar` input. If the column type of `PDS_Unified_Consumer_Address.Consumer_Key` ever changes, every `address_id` changes and the DE duplicates once. | Leave as is, but don't change the DE field type. Optionally make the input explicit with `CONVERT(varchar(36), Consumer_Key)` in a future change. |
| C17 | 🟡 Low | `03_address_and_extended_profile/LEGACY_extended_profile.sql` | **Gender and Boolean values aren't mapped** | PDS `Gender` and `Is_Verified` values are passed through untouched. If they don't match CIAM's vocabulary (e.g. `M` vs `male`, `Y` vs `true`), filters across legacy and CIAM give inconsistent results. | Confirm the CIAM value sets and add CASE mappings. |

---

## Open questions

1. **cidaas ID ↔ PDS key.** Will CIAM DEs use the cidaas `sub` as `consumer_id`? Is there, or will there be, a crosswalk to the PDS `Unified_Consumer_Key`? If not, is email the agreed match key?
2. **What happens to the PDS source DEs in SFMC at cutoff?** Do they freeze, or does the final export overwrite them with empty or partial data? (This determines the severity of C1.)
3. **`Load_Date`.** Does the `PDS_Unified_Website_Engagament` DE have a `Load_Date` field, so the column exists but is never filled, or does the interaction query error?
4. **Why did the last run error?** The run history should show which activity failed.
5. **CIAM value formats** for country, mobile number, brand, gender and the Booleans, and whether CIAM stores email lower-cased.
6. **`interests_sub` / `interests_value`.** Is adding them confirmed, and what should they contain (subcategory / value, `;`-separated like `data_interests`)?
7. **Consent in CIAM format.** Should legacy consent be reshaped into a CIAM consent DE, or will audiences always use OneTrust + the exclusion list?
8. **Is `LEAST()` / `GREATEST()` supported** by the SFMC query engine for this account? They are recent T-SQL functions. The DE has data, but it may have been loaded by an earlier version of the query.
9. **Should affinities without an `Engagement_Key`** be represented anywhere in the CIAM format?
