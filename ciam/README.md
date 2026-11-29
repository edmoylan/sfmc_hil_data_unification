# Phase 2: Unified PDS → CIAM (cidaas) format

This phase reshapes the unified PDS data from [phase 1](../pds/) into the **CIAM (cidaas) data extension structure** (the `LEGACY_*` DEs). Legacy consumers can then sit alongside new CIAM consumers in SFMC and be queried the same way.

- [Background](#background)
- [Automation and run order](#automation-and-run-order)
- [Field mappings](#field-mappings)
- [Identity resolution](#identity-resolution)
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

## Identity resolution

A second automation, **`CIAM_IdentityResolution`**, merges legacy consumers (`LEGACY_profile`) and CIAM consumers (`profile`) into **one person per email**. It then builds unified profile and interaction DEs, CIAM brand audiences and reporting on top.

| | |
|---|---|
| Automation | **`CIAM_IdentityResolution`** (30 SQL query activities in 19 steps) |
| Query folders | `Query/CIAM/Identity Resolution` (steps 1–8), `Query/CIAM/Legacy Data` (`UNIFIED_profile`), `Query/CIAM` (`UNIFIED_interaction_*`), `Query/CIAM/Audience Unification` (audiences), `Query` (reporting), `Query/System` (exclusion list) |
| DE folders | `CIAM Integration/Identity Resolution`, `CIAM Integration/Unified Data`; CIAM source DEs in `CIAM Integration` |
| Schedule | Daily, **currently paused**. The last run shown **completed** on 27 Nov 2026. |
| Depends on | `CIAM_Legacy_Data`, which must run first because step 1 reads `LEGACY_profile` and step 10 reads `LEGACY_interaction_*`. The `01_` prefix of `01_identity_resolution/` was chosen to match the request and does **not** mean it runs before `01_profile/`. |

### Step table

Steps 1–8 live in [`01_identity_resolution/`](01_identity_resolution/) and mirror the [PDS phase 1 algorithm](../pds/01_identity_resolution/), with `consumer_id` in place of `Consumer_Key`. Every activity writes to a DE with the same name as the activity.

| Step | Query | Action | Target DE primary key | What it does |
|---|---|---|---|---|
| 1 | `CIAM_MatchKeys` | Overwrite | `consumer_id` + `Match_Key` | `UNION` of `LEGACY_profile` and CIAM `profile`: one row per consumer with their **raw `email`** as `Match_Key` |
| 2 | `CIAM_InitialIdentity` | Overwrite | `consumer_id` + `Group_ID` | Self-join on `Match_Key`. Each consumer's `group_id` is the lowest `consumer_id` sharing their email. |
| 3 | `CIAM_MergedIdentities` | Overwrite | `consumer_id` + `Computed_Group` | Follows one more hop (`group_id` of `group_id`) to get `computed_group` |
| 4 | `CIAM_DistinctGroups` | Overwrite | `Computed_Group` | Distinct groups |
| 5 | `CIAM_GroupMapping` | Overwrite | *(none)* | Per group, `MIN()` of the existing `unified_consumer_id` and `unified_Date` of its members in `CIAM_IdentityLink` |
| 6 | `CIAM_AllGroups` | Overwrite | *(none)* | Reuses the existing key, otherwise `CAST(NEWID() AS VARCHAR(36))` |
| 7 | `CIAM_IdentityLink_Intermediate` | Overwrite | `consumer_id` | Re-maps already-linked consumers to their group's current key and keeps their original date |
| 8 | `CIAM_IdentityLink` | **Update** | `consumer_id` + `unified_consumer_id` | Intermediate rows plus newly seen consumers. This is the persistent link table. |

Steps 9–19 (downstream of identity resolution) are kept for completeness:

| Step | Query (folder) | Action | Target DE (primary key) | What it does |
|---|---|---|---|---|
| 9 | `UNIFIED_profile` ([`04_unified/`](04_unified/)) | Update | `UNIFIED_profile` (`consumer_id`) | One row per unified person from `profile` ∪ `LEGACY_profile`. **The CIAM row wins**, then the most recent `updated_time`. `ciam_id` = `MAX` of the person's cidaas IDs. Consumers with no link keep their source ID. |
| 10 | `UNIFIED_interaction_heineken` / `_birramoretti` / `_coors` | Update | same name (`interaction_id` + `unified_consumer_id`) | `LEGACY_interaction_<brand>` ∪ CIAM interaction DE(s), re-keyed to the unified ID. Keeps `ciam_id` and `pds_unified_id`. Heineken uses `interaction_greenlight` + `interaction_uncapped`, Birra Moretti `interaction_moretti_experience`, Coors `interaction_coors_2026`. |
| 11 | `HIL_WebPower_ExclusionList` | Update | same name | **Identical** to [`shared/suppression/HIL_WebPower_ExclusionList.sql`](../shared/suppression/HIL_WebPower_ExclusionList.sql), so it isn't duplicated here |
| 12 | `HNK` / `BM` / `Coors` `_CIAM_FullAudience_WithOptOuts` ([`05_brand_audiences/a_with_optouts/`](05_brand_audiences/a_with_optouts/)) | Overwrite | same name | One row per **normalised email** (`LOWER(LTRIM(RTRIM()))`, valid-email pattern) from `UNIFIED_profile` ⋈ `UNIFIED_interaction_<brand>`. `Consumer_Key` = SHA-256 of the email. |
| 13 | `…_CIAM_FullAudience_OptIn_WithBounces` ([`b_…`](05_brand_audiences/b_optin_with_bounces/)) | Overwrite | same name | Requires `CONFIRMED` in OneTrust `IRELANDMARKETING` **and** the brand `_Transformed` table (`EXISTS`) |
| 14 | `…_CIAM_FullAudience` ([`c_…`](05_brand_audiences/c_final_audience/)) | Overwrite | same name | Stage 13 minus `HIL_WebPower_ExclusionList`. This is the **sendable** audience. |
| 15 | `Records_CIAM_ByCampaign_PDSupdate`, `Records_CIAM_ByBrand` ([`06_reporting/`](06_reporting/)) | Update | `Records_CIAM_ByCampaign`, `Records_CIAM_ByBrand` | Copies phase 1 `Records_ByCampaign` (top 10,000); `Volume_All` per brand |
| 16 | `Records_CIAM_ByCampaign_CIAMupdate_All`, `Records_CIAM_ByBrand_WithBounces` | Update | 〃 | CIAM campaigns keyed by SHA-256 of `campaign + '_' + data_sub_campaign`; opt-in-with-bounces volume per brand |
| 17 | `…_CIAMupdate_WithBounces`, `Records_CIAM_ByBrand_OptIn` | Update | 〃 | |
| 18 | `…_CIAMupdate_OptIn` | Update | `Records_CIAM_ByCampaign` | |
| 19 | `…_CIAMupdate_WithBounces_New` | Update | `Records_CIAM_ByCampaign` | Counts each person only against their **first** interaction per brand |

There are **no CIAM audiences or `UNIFIED_interaction_*` queries for Orchard Thieves, Madri or Beamish**. `UNIFIED_interaction_madri`, `_orchardthieves`, `_beamish`, `UNIFIED_address` and `UNIFIED_extended_profile` exist but have 0 rows, and no query fills them. The CIAM `address` and `extended_profile` DEs aren't read by any query.

### Match keys and normalisation

**Business rule: email is the consumer.** Each email belongs to exactly one consumer and never changes. Within each source, every record has its own email, so a group can hold **at most two records**: one legacy and one CIAM record with the same email.

| | CIAM identity resolution (deployed `CIAM_MatchKeys`) | Proposed `CIAM_MatchKeys_v2` | PDS phase 1 (`PDS_MatchKeys`) | CIAM audiences (step 12) |
|---|---|---|---|---|
| Fields matched | **Email only.** No cidaas `sub`, no phone. | Email only | Email only | n/a, one row per email |
| Normalisation | **None.** Raw `email` from both sources. (Legacy emails were lower-cased in phase 1; CIAM emails are as received.) | `LOWER(LTRIM(RTRIM()))`, the same as the audiences | `LOWER()` | `LOWER(LTRIM(RTRIM()))` |
| NULL email | Can't be stored (`Match_Key` is a NOT NULL key field), so these consumers are **left out** of identity resolution | Own identity: `Match_Key = 'noemail:' + consumer_id` | Excluded | Excluded |
| Blank / whitespace / invalid email | **Kept as is.** All blank-email consumers would share one match key and be merged. | Own identity (`'noemail:' + consumer_id`) | Kept as is | Excluded (`LIKE '%_@_%._%'`) |
| Hashing | None | None | None | SHA-256 → `Consumer_Key`, same format as phase 1 audiences |

SFMC compares text **case-insensitively** and ignores trailing spaces in `=`, so differences in casing and trailing whitespace don't stop matches today. **Empty and missing emails do matter**; see [Consumers without an email](#consumers-without-an-email) and [C19](#concerns).

Each source record contributes exactly **one** match key: `CIAM_MatchKeys`, `CIAM_InitialIdentity`, `CIAM_MergedIdentities` and `CIAM_IdentityLink` all hold 230,640 rows. A group is therefore simply "the records sharing one email". The **transitive-merge depth** limit of the PDS algorithm (step 3 resolves one extra hop) can't bite. It would matter only if a second match key (phone, cidaas `sub`) were added.

### Consumers without an email

Email is the identity, so a consumer with no usable email (NULL, blank, whitespace-only, or not email-shaped such as `n/a`) **can't be matched to anyone and must be a separate person**.

- **Deployed query:**
  - NULL emails can't be written to `CIAM_MatchKeys`. These consumers never get a link, and `UNIFIED_*` falls back to their source ID. That is the likely cause of the 33 records missing from `CIAM_MatchKeys`.
  - A blank email (`''`) would be stored. Every blank-email consumer would then share one match key, and so one unified key, merging unrelated people.
  - **Checked 29 Nov 2026:** `SELECT Match_Key, COUNT(*) FROM CIAM_MatchKeys GROUP BY Match_Key HAVING COUNT(*) > 2` returned **no rows**. No such merged group exists today, so **no cleanup is needed**.
- **Proposed [`CIAM_MatchKeys_v2.sql`](01_identity_resolution/CIAM_MatchKeys_v2.sql):**
  - It gives each such consumer a match key that can never equal a real email or another consumer's key: `'noemail:' + consumer_id`.
  - Steps 2–8 are unchanged. Each of these consumers forms a group of one, gets their own `NEWID()` key in step 6, and keeps it on later runs through `CIAM_IdentityLink`.
  - Downstream, they get their own `UNIFIED_profile` row, and their interactions attach to them. Email audiences still exclude them, because step 12 requires a valid email.
  - To treat only NULL and blank as "no email", and let invalid values match as they are, remove the `NOT LIKE` line.

**Deploying `CIAM_MatchKeys_v2`:**
1. Run this check first. It finds records whose emails differ only by leading spaces; such records are currently separate but would merge under v2:
   ```sql
   SELECT LOWER(LTRIM(RTRIM(Match_Key))) AS normalised_key, COUNT(*) AS consumers
   FROM CIAM_MatchKeys
   GROUP BY LOWER(LTRIM(RTRIM(Match_Key)))
   HAVING COUNT(*) > 2 OR COUNT(DISTINCT Match_Key) > 1
   ```
   If it returns no rows, the switch can't re-key anyone; see [C18](#concerns) for what to do if it does.
2. Replace the SQL of the `CIAM_MatchKeys` query activity with the v2 query.
3. Run the automation. Expect `CIAM_MatchKeys`, `CIAM_IdentityLink` and `UNIFIED_profile` to grow by roughly the number of NULL-email consumers (about 33). No existing group should change.
4. Rerun the `HAVING COUNT(*) > 2` check from above. It should still return nothing.

**Subscriber keys line up across phases.** Phase 1 and CIAM audiences both use `Consumer_Key` = lower-case hex SHA-256 of the lower-cased email. The same person therefore gets the same `Consumer_Key` in both, provided their email has no stray whitespace (CIAM trims, phase 1 doesn't).

### How unified keys are assigned and kept stable

1. **New groups** (no member has a link yet) get `CAST(NEWID() AS VARCHAR(36))` in `CIAM_AllGroups`. That key is written to `CIAM_IdentityLink` in step 8.
2. **Existing groups:** on the next run, `CIAM_GroupMapping` finds the key through the members' `CIAM_IdentityLink` rows and reuses it (`MIN(unified_consumer_id)` if several).
3. `CIAM_IdentityLink` uses **Update**, so links persist between runs, and `unified_Date` keeps the date the consumer was first linked.

**Is this the `LEGACY_address` problem?** No. `NEWID()` runs only when no key exists yet, and its result is persisted and reused. Emails are unique and never change, so a group's membership only ever **grows**: a CIAM record joins an existing legacy record, or the other way round. The newcomer has no link yet and simply inherits the existing key. **A person therefore keeps the same unified key on every daily run.** The only way two already-keyed records could end up in one group is a change to how match keys are built, such as deploying `CIAM_MatchKeys_v2`. The pre-deploy check above covers that ([C18](#concerns)).

`CIAM_AllGroups` outputs the date as `date_added`, but its DE field is `Unified_Date` (default: current date). The preserved date is therefore discarded, and new link rows get the current date ([C26](#concerns)). Phase 1 `PDS_AllGroups` has the same alias.

### How CIAM identities relate to the PDS `Unified_Consumer_Key`

`CIAM_IdentityLink` is a **cross-source link table that creates a new, third key space**:

```
PDS Consumer_Key ──PDS_IdentityLink──▶ PDS Unified_Consumer_Key ═ LEGACY_*.consumer_id ─┐
                                                                                       ├─CIAM_IdentityLink──▶ unified_consumer_id (new GUID)
cidaas sub ═ profile.consumer_id ─────────────────────────────────────────────────────┘
```

- `CIAM_IdentityLink.consumer_id` holds **either** a PDS `Unified_Consumer_Key` (legacy rows) **or** a cidaas `sub` (CIAM rows), mixed in one column with **no source flag**.
- `unified_consumer_id` is generated in `CIAM_AllGroups` and is **neither** a PDS key nor a cidaas ID. `PDS_IdentityLink` is not read or changed.
- Downstream, `UNIFIED_profile.consumer_id` is the CIAM unified key, or the source ID when a record has no link. `UNIFIED_profile.ciam_id` holds one cidaas `sub`. `UNIFIED_interaction_*` keeps both `ciam_id` and `pds_unified_id`.
- ⚠️ CIAM audiences have a column called `Unified_Consumer_Key` holding the **CIAM** unified key. Phase 1 audiences have a column with the same name holding the **PDS** key ([C23](#concerns)).

### DE reference

From the DE screenshots (record counts as shown on 29 Nov 2026). 🔑 = primary key; *NN* = not nullable; Text fields show their length. Audience and reporting DEs weren't in the screenshots.

**`CIAM Integration/Identity Resolution`**

| DE | Records | Fields |
|---|---|---|
| `CIAM_MatchKeys` | 230,640 | 🔑 `consumer_id` Text(254) NN · 🔑 `Match_Key` Text(254) NN |
| `CIAM_InitialIdentity` | 230,640 | 🔑 `consumer_id` Text(254) NN · 🔑 `Group_ID` Text(254) NN |
| `CIAM_MergedIdentities` | 230,640 | 🔑 `consumer_id` Text(254) NN · 🔑 `Computed_Group` Text(254) NN |
| `CIAM_DistinctGroups` | 226,202 | 🔑 `Computed_Group` Text(254) NN |
| `CIAM_GroupMapping` | 226,202 | `computed_group` Text(254) · `existing_unified_consumer_id` Text(254) · `Unified_Date` Date. **No primary key.** |
| `CIAM_AllGroups` | 226,202 | `computed_group` Text(254) · `unified_consumer_id` Text(254) · `Unified_Date` Date (default *Current date*). **No primary key.** |
| `CIAM_IdentityLink_Intermediate` | 230,634 | 🔑 `consumer_id` Text(254) NN · `unified_consumer_id` Text(254) NN · `Unified_Date` Date |
| `CIAM_IdentityLink` | 230,640 | 🔑 `consumer_id` Text(254) NN · 🔑 `unified_consumer_id` Text(254) NN · `Unified_Date` Date |

**`CIAM Integration`** (CIAM source DEs)

| DE | Records | Fields |
|---|---|---|
| `profile` | 6,679 | 🔑 `consumer_id` Text(255) NN · `created_time` Date NN · `updated_time` Date · `given_name`, `family_name`, `middle_name`, `email` Text(255) · `email_verified` Boolean · `mobile_number` Text(255) · `mobile_number_verified` Boolean · `locale` Text(255) · `birthdate` Date · `one_trust_token` Text(255) |
| `extended_profile` | 1 | 🔑 `consumer_id` Text(255) NN · `gender`, `legal_age` Text(255) |
| `address` | 6,376 | 🔑 `address_id` Text(255) NN · `consumer_id` Text(255) NN · `type`, `address_line_1`, `address_line_2`, `postal_code`, `city`, `state`, `district`, `country` Text(255) |
| `interaction_uncapped` | 3,244 | 🔑 `interaction_id` Text(255) NN · `consumer_id`, `brand`, `opco`, `campaign` Text(255) · `interaction_time` Date · `created_time` Date NN · `data_end_date`, `data_start_date`, `data_event_name`, `data_event_location`, `data_event_date`, `data_submission_id`, `data_submission_time`, `data_source`, `data_sub_campaign`, `data_webpage_url`, `data_interests`, `external_id` Text(255) |
| `interaction_greenlight` | 2,073 | Same fields as `interaction_uncapped` (`external_id` listed third) |
| `interaction_moretti_experience` | 2,451 | Same fields as `interaction_uncapped` |
| `interaction_coors_2026` | 287 | Same fields as `interaction_uncapped` |

**`CIAM Integration/Unified Data`**

| DE | Records | Fields |
|---|---|---|
| `UNIFIED_profile` | 226,203 | 🔑 `consumer_id` Text(255) NN, then the same fields as `profile` (all nullable, `created_time` included) + `ciam_id` Text(255) |
| `UNIFIED_interaction_heineken` | 343,308 | 🔑 `interaction_id` Text(255) NN · 🔑 `unified_consumer_id` Text(255) NN, then the `interaction_*` fields (`created_time` nullable) + `ciam_id`, `pds_unified_id` Text(255) |
| `UNIFIED_interaction_birramoretti` | 155,948 | Same as `UNIFIED_interaction_heineken` |
| `UNIFIED_interaction_coors` | 166,071 | Same as `UNIFIED_interaction_heineken` |
| `UNIFIED_interaction_madri` / `_orchardthieves` / `_beamish` | 0 / 0 / 0 | Same as `UNIFIED_interaction_heineken`. **No query fills these.** |
| `UNIFIED_extended_profile` | 0 | 🔑 `consumer_id` Text(255) NN · `gender`, `legal_age` Text(255). **No query fills this.** |
| `UNIFIED_address` | 0 | 🔑 `address_id` Text(255) NN · 🔑 `consumer_id` Text(255) NN, then the `address` fields. **No query fills this.** |

**Count checks**

| Check | Result |
|---|---|
| `MatchKeys` = `InitialIdentity` = `MergedIdentities` = `IdentityLink` = 230,640 | ✅ One match key and one link per consumer. No duplicate links yet. |
| `DistinctGroups` = `GroupMapping` = `AllGroups` = 226,202 | ✅ About 4,400 records were merged into someone else's group |
| `IdentityLink_Intermediate` 230,634 vs `IdentityLink` 230,640 | ✅ 6 consumers were new on that run |
| `profile` 6,679 + `LEGACY_profile` 223,994 = 230,673 vs `MatchKeys` 230,640 | ⚠️ **33 records missing** from identity resolution. These are most likely NULL-email consumers that can't be stored in the NOT NULL `Match_Key`; `CIAM_MatchKeys_v2` includes them ([Consumers without an email](#consumers-without-an-email)). The `LEGACY_profile` count comes from an earlier screenshot. |
| No `Match_Key` shared by more than 2 records (query run 29 Nov 2026) | ✅ No blank-email "super group". Consistent with the rule that each email is one consumer (at most one legacy + one CIAM record). |
| `UNIFIED_profile` 226,203 vs 226,202 groups | ⚠️ One extra row. Consistent with Update never deleting rows for retired keys ([C20](#concerns)). |
| `UNIFIED_interaction_coors` 166,071 = 165,784 legacy + 287 CIAM | ✅ Exact |
| `UNIFIED_interaction_heineken` 343,308 vs 337,993 + 2,073 + 3,244 = 343,310 | ✅ Within 2 |
| `UNIFIED_interaction_birramoretti` 155,948 vs 153,528 + 2,451 = 155,979 | ⚠️ 31 fewer. Possibly `interaction_id` overlaps between sources (the `ROW_NUMBER` keeps one). Snapshot dates also differ. |

### Transcription notes

The folder contained `.sql` exports as well as screenshots. Every line visible in a screenshot matches its export exactly, so the exports were copied byte for byte rather than retyped, and **no `[UNREADABLE]` markers were needed**.

- **Fully verified against the screenshots** (the whole query was visible): all 8 identity-resolution queries, the three `…_CIAM_FullAudience` queries and `Records_CIAM_ByCampaign_PDSupdate`.
- **Partly verified.** The screenshots show only lines 1–17/18, so the remaining lines come **from the export alone**:
  - `UNIFIED_profile` and the three `UNIFIED_interaction_*` queries.
  - The three `_WithOptOuts` queries. Line 15 is also cut off on the right; the export shows it ends `AS Consumer_Key,`.
  - The three `_OptIn_WithBounces` queries.
  - `Records_CIAM_ByBrand`, `_WithBounces` and `_OptIn`.
  - The four `Records_CIAM_ByCampaign_CIAMupdate_*` queries. Line 11 is cut off on the right in three of them.
- **Fixes** are saved as `_v2.sql` next to the originals, which are left untouched.

---

## Join key: legacy ↔ CIAM

**`consumer_id` in every `LEGACY_*` DE is the PDS `Unified_Consumer_Key`** from `PDS_IdentityLink`. It is a GUID generated by `NEWID()` in phase 1 (`PDS_AllGroups`) and kept stable across runs. **It is not a cidaas `sub` / user ID.**

Nothing in this SQL maps PDS unified keys to cidaas IDs. As things stand:

- `consumer_id` values from legacy and CIAM DEs live in **separate ID spaces**. A cidaas `sub` is also a UUID, so the two look identical but never match. Joining legacy to CIAM on `consumer_id` silently returns nothing.
- The only shared attribute is **email** (`LEGACY_profile.email`, lower-cased). Mobile number could be a second key once formats are aligned.
- A legacy consumer who later registers in CIAM will exist **twice**: once under the PDS key and once under their cidaas `sub`.
- Phase 1 audiences use yet another key: their `Consumer_Key` column is the **SHA-256 hash of the email**, with `Unified_Consumer_Key` alongside.

**Update:** `CIAM_IdentityResolution` now builds this crosswalk. `CIAM_IdentityLink` maps both PDS unified keys and cidaas `sub`s to a new `unified_consumer_id`, matched on email. See [Identity resolution](#identity-resolution).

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
| C5 | 🟠 Medium | `LEGACY_*` `consumer_id` | **Legacy and CIAM IDs can't be joined directly** (*partly resolved*: `CIAM_IdentityLink` now provides the crosswalk, but see C19 and C32) | `consumer_id` is the PDS unified GUID and the CIAM DEs presumably use the cidaas `sub`. Both are UUIDs, so a join on `consumer_id` returns nothing without any error. People in both systems appear twice (wrong counts, duplicate sends). | Build a crosswalk DE (PDS unified key ↔ cidaas `sub`) on normalised email, and phone once aligned. Consider an `id_source` column so the two ID spaces can't be confused. |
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

### Identity resolution concerns (`CIAM_IdentityResolution`)

| # | Priority | File(s) | Concern | Why it matters | Recommended fix |
|---|---|---|---|---|---|
| C18 | 🟡 Low | `CIAM_IdentityLink` DE (primary key `consumer_id` + `unified_consumer_id`, Update), `01_identity_resolution/CIAM_GroupMapping.sql`, `CIAM_IdentityLink_Intermediate.sql` | **Two already-keyed records merging would leave duplicate links** | Emails are unique and never change, so in normal running a group only gains members **without** a key, and keys stay stable. Two records that already have *different* keys can only end up in one group if the way match keys are built changes. One example is deploying `CIAM_MatchKeys_v2` when two records' emails differ only by leading spaces. In that case `GroupMapping` keeps `MIN()` of the two keys. Because the link table's primary key includes `unified_consumer_id`, Update **adds** a second link row instead of replacing the old one. The next run would then produce two rows for that consumer in `CIAM_IdentityLink_Intermediate` (primary key `consumer_id`) and fail with a primary-key violation. | Run the pre-deploy check in [Consumers without an email](#consumers-without-an-email) before changing match-key logic. If it returns rows, remove the losing key's rows from `CIAM_IdentityLink` and `UNIFIED_*` before the first run. As hygiene, consider making `consumer_id` alone the primary key of `CIAM_IdentityLink`, so a consumer can never hold two links. |
| C19 | 🟠 Medium | `01_identity_resolution/CIAM_MatchKeys.sql` | **Consumers without a usable email aren't handled** | Email is the identity, so a consumer without one must be a separate person. Today, **NULL** emails can't be stored in the NOT NULL `Match_Key`. Those consumers are left out of identity resolution, get no link, and appear in `UNIFIED_*` under their source ID, a different key space (likely the 33 missing records). A **blank** email *would* be stored, and every blank-email consumer would share one match key and **merge into one person**. The 29 Nov 2026 check found **no such group**, so the impact today is limited to the NULL-email consumers, but nothing prevents it in future. The match key also isn't trimmed or lower-cased, unlike the audiences (casing and trailing spaces are harmless in SFMC; leading spaces aren't). | Deploy [`CIAM_MatchKeys_v2.sql`](01_identity_resolution/CIAM_MatchKeys_v2.sql) as the new SQL of the `CIAM_MatchKeys` activity. It normalises valid emails and gives every consumer without a usable email their own key, `'noemail:' + consumer_id`. Follow the deployment steps in [Consumers without an email](#consumers-without-an-email). |
| C20 | 🟠 Medium | `04_unified/UNIFIED_profile.sql` (Update, primary key `consumer_id`), `04_unified/UNIFIED_interaction_*.sql` (Update, primary key `interaction_id` + `unified_consumer_id`) | **Key changes leave stale profile rows and duplicate interactions** | When a person's unified key changes (rare, since emails are fixed; see C18), new rows are inserted under the new key and the old ones are **never removed**. Interactions are then counted twice, "ghost" profiles stay in `UNIFIED_profile` (already 226,203 rows vs 226,202 groups), and first-interaction dates and person counts in reporting are inflated. As with C3, **deletions never propagate**: a consumer erased in CIAM or PDS stays in `UNIFIED_*` indefinitely. Audiences de-duplicate by email, which limits duplicate sends but not wrong counts. | Make `interaction_id` alone the primary key of `UNIFIED_interaction_*` (plus a source column if IDs could collide across sources). Alternatively, switch `UNIFIED_*` to Overwrite with a row-count guard (C1). Add an erasure process, and reconcile current counts. |
| C21 | 🟠 Medium | `04_unified/UNIFIED_profile.sql` | **Survivorship is whole-row: a sparse CIAM record beats a complete legacy record** | `ORDER BY src_priority` always picks the CIAM row, even if `given_name`, `mobile_number` or `birthdate` are empty there and filled in the legacy row. Audiences then lose `First_Name` and `Phone_Number` for people who re-registered in CIAM. | Choose per field: e.g. `COALESCE(MAX(CASE WHEN src_priority = 1 THEN given_name END), MAX(CASE WHEN src_priority = 2 THEN given_name END))`, grouped by unified ID. |
| C22 | 🟠 Medium | `04_unified/UNIFIED_profile.sql` (`ciam_id`), `06_reporting/Records_CIAM_ByCampaign_CIAMupdate_WithBounces.sql`, `…_OptIn.sql` | **`ciam_id` holds only one cidaas ID per person, but reporting joins on it** | `ciam_id = MAX(cidaas sub)`. A person with two CIAM accounts (now merged by email) keeps only one, so `ON p.ciam_id = u.consumer_id` misses the other account's interactions and **undercounts opt-in volumes**. It also joins on a field that isn't a primary key. `_WithBounces_New` already avoids this by going through `UNIFIED_interaction_*`. | Map interactions through `UNIFIED_interaction_*` (as `_New` does) or through `CIAM_IdentityLink`, not through `ciam_id`. |
| C23 | 🟠 Medium | `05_brand_audiences/*` vs phase 1 `pds/03_brand_audiences/*` | **`Unified_Consumer_Key` means different things in PDS and CIAM audiences** | In phase 1 audiences it is the **PDS** unified key; in CIAM audiences it is the **CIAM** unified key. A join or union across the two on this column silently matches nothing or mixes key spaces. | Rename the CIAM column (e.g. `CIAM_Unified_Consumer_Key`), or document it clearly. Join PDS and CIAM audiences on `Consumer_Key` (email hash), which is consistent across both. |
| C24 | 🟠 Medium | `05_brand_audiences/a_with_optouts/HNK_CIAM_FullAudience_WithOptOuts.sql` | **Heineken `Brand_Code` is derived from the latest interaction's `brand`** | BM and Coors hard-code their brand code, but HNK maps `i.brand` through a CASE with `ELSE i.brand`. A CIAM Greenlight or Uncapped interaction whose `brand` isn't exactly `heineken` produces a raw value instead of `B0001`. Reporting that joins on `Brand_Code = 'B0001'` then **drops those people** from opt-in counts. | Deploy [`HNK_CIAM_FullAudience_WithOptOuts_v2.sql`](05_brand_audiences/a_with_optouts/HNK_CIAM_FullAudience_WithOptOuts_v2.sql) (hard-codes `'B0001'`, everything else unchanged). |
| C25 | 🟠 Medium | `01_identity_resolution/*` (steps 1–7 Overwrite) | **PDS cutoff freezes legacy identities rather than wiping them** | If `LEGACY_profile` is emptied at cutoff (C1), steps 1–7 rebuild from CIAM `profile` alone. `CIAM_IdentityLink` and `UNIFIED_*` are Update, so legacy rows **survive but stop updating**. A legacy consumer who later registers in CIAM no longer matches their legacy record, gets a **new key**, and ends up with two `UNIFIED_profile` rows (audiences de-duplicate by email, but counts and key choice drift). Frozen legacy rows also can't be erased (C3). | Snapshot `LEGACY_profile` before cutoff and point step 1 at the snapshot. Add an SFMC Verification activity that stops the automation if `LEGACY_profile` drops below a row threshold. |
| C26 | 🟡 Low | `01_identity_resolution/CIAM_AllGroups.sql` | **`date_added` alias doesn't match the DE field `Unified_Date`** | The preserved group date from `GroupMapping` is discarded. `Unified_Date` falls back to the DE default (current date), so step 8 dates new members of existing groups "today". This is harmless today but misleading. Phase 1 has the same alias. | Decide which date is intended. Either alias it `AS Unified_Date`, or drop the `COALESCE`. Not changed here, because the right behaviour is a product decision. |
| C27 | 🟡 Low | `CIAM_GroupMapping`, `CIAM_AllGroups` DEs | **No primary key on tables that are joined on `computed_group`** | Steps 6–8 join these on `computed_group` without an index. That's fine at 226k rows, but timeout risk grows with volume, or immediately if a large blank-email group ever forms (C19). | Make `computed_group` the primary key of both DEs. |
| C28 | 🟡 Low | `05_brand_audiences/b_*`, `c_*` | **`Consent_Status` is selected but never filled** | Stage a doesn't output it, so it is always empty, the same as phase 1 after the consent removal. | Drop it from stages b/c or populate it deliberately. |
| C29 | 🟡 Low | `06_reporting/Records_CIAM_ByBrand*.sql` | **Brand report mixes sources and omits Beamish** | HNK/BM/Coors come from CIAM audiences, while Orchard Thieves and Madri come from **phase 1 PDS-only** audience DEs, which go stale after cutoff. Beamish is missing entirely. | Build CIAM audiences for OT, Madri and Beamish, or label the report clearly. |
| C30 | 🟡 Low | `05_brand_audiences/a_with_optouts/*` | **OpCo values are inconsistent** | HNK defaults NULL to `'IE001OC'`, BM/Coors pass it through, and legacy rows carry `'ie01'`. | Agree one OpCo code and map it consistently. |
| C31 | 🟡 Low | `06_reporting/Records_CIAM_ByCampaign_CIAMupdate_All.sql` | **`Volume_All` counts cidaas accounts, not people** | `COUNT(DISTINCT u.consumer_id)` uses the cidaas ID, while the opt-in stages count unified people, so the funnel stages aren't comparable. | Count unified IDs through `UNIFIED_interaction_*`. |
| C32 | 🟡 Low | `CIAM_IdentityLink` DE | **Mixed ID spaces without a source flag** | `consumer_id` holds both PDS keys and cidaas IDs, both UUID-shaped, so you can't tell which system a link came from. | Add an `id_source` column (`PDS` / `CIAM`) in step 1 and carry it through. |

Checks that came back **clean**:
- No `NEWID()` / time-based value is regenerated each run into an Update primary key; `NEWID()` runs only for new groups and is persisted.
- **Key stability:** emails are unique and never change, so a group only gains members without a key, and each person keeps the same unified key on every run.
- **No blank-email merge today:** no `Match_Key` is shared by more than 2 records (checked 29 Nov 2026).
- No multi-column OR filters, and no `ROW_NUMBER()` ordered on CASE expressions.
- The CIAM layer uses real Date fields, so there's no text-date sorting beyond what `LEGACY_*` inherits (C12).
- One-to-many joins in audiences and `UNIFIED_*` are de-duplicated with `ROW_NUMBER()`.

---

## Open questions

1. ~~**cidaas ID ↔ PDS key.**~~ *Answered by `CIAM_IdentityResolution`:* CIAM DEs use the cidaas `sub` as `consumer_id`, and `CIAM_IdentityLink` maps it and the PDS key to a new `unified_consumer_id`, matched on email.
   - Still open: should the cidaas `sub` or phone become additional match keys?
2. **What happens to the PDS source DEs in SFMC at cutoff?** Do they freeze, or does the final export overwrite them with empty or partial data? (This determines the severity of C1.)
3. **`Load_Date`.** Does the `PDS_Unified_Website_Engagament` DE have a `Load_Date` field, so the column exists but is never filled, or does the interaction query error?
4. **Why did the last run error?** The run history should show which activity failed.
5. **CIAM value formats** for country, mobile number, brand, gender and the Booleans, and whether CIAM stores email lower-cased.
6. **`interests_sub` / `interests_value`.** Is adding them confirmed, and what should they contain (subcategory / value, `;`-separated like `data_interests`)?
7. **Consent in CIAM format.** Should legacy consent be reshaped into a CIAM consent DE, or will audiences always use OneTrust + the exclusion list?
8. **Is `LEAST()` / `GREATEST()` supported** by the SFMC query engine for this account? They are recent T-SQL functions. The DE has data, but it may have been loaded by an earlier version of the query.
9. **Should affinities without an `Engagement_Key`** be represented anywhere in the CIAM format?

**Identity resolution**

10. **Are the 33 records missing from `CIAM_MatchKeys` NULL-email consumers?** Check with `SELECT COUNT(*) FROM profile WHERE email IS NULL` (and the same on `LEGACY_profile`). If so, `CIAM_MatchKeys_v2` brings them in.
11. ~~**How often do CIAM users change their email?**~~ *Answered:* never. Email is the consumer's identity, so C18 has been downgraded to Low.
12. **What is the primary key of phase 1 `PDS_IdentityLink`?** PDS consumers can have several emails in `PDS_Communication`, so PDS groups can change in ways CIAM groups can't. If the primary key includes the unified key, duplicate links (as in C18) are possible there.
13. **Are `UNIFIED_address`, `UNIFIED_extended_profile` and `UNIFIED_interaction_madri` / `_orchardthieves` / `_beamish` planned?** They exist empty, and no CIAM interaction DEs exist for those brands.
14. **Why is `CIAM_IdentityResolution` paused**, and is it meant to run daily after `CIAM_Legacy_Data`?
15. **Which `Unified_Date` is intended** for new members of an existing group: the group's original date, or the day they joined (C26)?
