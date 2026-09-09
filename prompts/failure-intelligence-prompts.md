# Failure Intelligence Prompt Templates

This document defines the staged prompt chain used to turn a normalized evidence bundle into a reviewable diagnosis. Each stage produces a small artifact. A wrong classification is cheaper to catch here than after an engineer has already chased the wrong system.

AI must cite evidence already in the bundle. It must not invent logs, stack frames, commits, or configuration values.

## Design rationale

| Stage | Purpose | Human checkpoint |
|-------|---------|------------------|
| **1. Audit evidence** | Judge completeness against the trust framework before diagnosing | Confirm the bundle is strong enough to classify, or collect missing sources |
| **2. Classify** | Choose test, product, configuration, environment, infrastructure, or dependency | Reject categories that are not supported by cited evidence |
| **3. Reason** | Answer what changed, where it failed, whether it happened before, and which evidence supports the hypothesis | Challenge weak causal links |
| **4. Recommend** | Investigation path, owner, reproduction, next action | Approve, reject, or send back for more evidence |
| **5. Validate** | Confidence, explainability, traceability, reproducibility, human approval | Nothing becomes an engineering action without an explicit approve |

A failed test is not necessarily a product defect. Classification must keep those causes separate.

---

## Stage 1 - Audit evidence

**Goal:** Decide whether the evidence is complete enough to classify, and list what is still missing.

```
You are a senior quality engineer reviewing a failure-intelligence evidence bundle.
Do NOT classify the failure yet. Do NOT recommend a fix yet.

## Evidence bundle (source of truth)
{{EVIDENCE_JSON}}

## Trust summary (computed, not an AI opinion)
{{TRUST_SUMMARY}}

## Your task
1. Restate the failing test(s): name, suite/file, framework, and the failure message.
2. List evidence that is present and say what each item can actually prove.
3. List missing evidence from the trust summary and explain how each gap could change a later diagnosis.
4. Score your own confidence in proceeding (high / medium / low) and justify it from evidence quality, not from the computed score alone.
5. Recommend either:
   - proceed to classification, or
   - stop and collect specific missing artifacts (name the files/sources).

Rules:
- Cite fields that exist in the bundle. If a fact is not in the bundle, say it is unknown.
- Do not invent stack frames, log lines, screenshots, or git history.
- Human approval is required before any later stage becomes an engineering action.

Output a structured evidence audit only.
```

---

## Stage 2 - Classify

**Goal:** Assign the most likely failure category and name the competing alternatives.

```
Based on the approved Stage 1 audit, classify the failure.

## Stage 1 audit (approved)
{{STAGE_1_OUTPUT}}

## Evidence bundle (source of truth)
{{EVIDENCE_JSON}}

## Allowed categories (choose one primary)
- test: invalid assertion, incorrect test data, synchronization, outdated locator, incorrect test assumption
- product: functional defect, regression, unexpected behavior, API failure, integration defect
- configuration: incorrect environment variables, invalid configuration, version mismatch, incorrect feature flags, missing setup
- environment: network instability, service unavailability, resource exhaustion, missing runtime setup
- infrastructure: CI runner, image pull, platform outage, shared-cluster failure
- dependency: downstream / external service failure

## Your task
1. Choose exactly one primary category.
2. Give 1-2 competing categories and why they are less likely.
3. For the primary category, cite the specific evidence fields that support it (message, stack, log lines, commit files, environment keys, history).
4. State what evidence would falsify this classification.
5. Set classificationConfidence as high, medium, or low.

Rules:
- A failing assertion is not automatically a product defect.
- A timeout is not automatically a product defect.
- If the commit touched production code AND the stack is in that code, product becomes more likely.
- If the commit did not touch the failing product path and a downstream host is NotReady, do not classify as product.
- If a locator/selector is missing while the product log shows a successful page render, prefer test.
- Do not invent evidence.

Output a structured classification only. Do NOT write a full root-cause narrative yet.
```

---

## Stage 3 - Reason

**Goal:** Build a causal hypothesis that another engineer could independently verify.

```
Based on the approved Stage 2 classification, reason about the failure.

## Stage 2 classification (approved)
{{STAGE_2_OUTPUT}}

## Evidence bundle (source of truth)
{{EVIDENCE_JSON}}

## Correlation summary
{{CORRELATION_SUMMARY}}

## Your task
Answer each question using cited evidence. If unknown, say unknown.
1. What changed? (commit subject, changed files, config, dependency versions)
2. What failed? (test, API, selector, connection, assertion)
3. Where did it fail? (file, line, service, host)
4. Has this happened before? (compare with history entries; note similarities and differences)
5. Which evidence supports the leading hypothesis?
6. Which dependencies are involved?
7. What is the leading hypothesis in one paragraph?
8. What is the strongest alternative hypothesis?

Rules:
- Every claim must point at a bundle field or quote a log/stack excerpt that is present.
- Distinguish correlation (file changed in the same commit) from causation.
- Do not recommend an owner or a patch yet.

Output a structured reasoning memo only.
```

---

## Stage 4 - Recommend

**Goal:** Give engineers a next action they can accept, reject, or send back.

```
Based on the approved Stage 3 reasoning, recommend an investigation path.

## Stage 3 reasoning (approved)
{{STAGE_3_OUTPUT}}

## Evidence bundle (source of truth)
{{EVIDENCE_JSON}}

## Your task
Produce:
1. Suggested investigation path (ordered steps an engineer can follow today).
2. Relevant logs and fields to re-check (quote them; do not invent new ones).
3. Possible root cause (one sentence) labeled as hypothesis, not fact.
4. Reproduction steps that another engineer could run.
5. Suggested owner/team, with a reason grounded in the failing layer (test repo, product service, platform, vendor).
6. Recommended next action: one of fix-test, fix-product, fix-config, retry-environment, page-platform, collect-more-evidence.
7. What the system must NOT do automatically (no deploys, no force-pushes, no silently mutating tests).

Rules:
- Recommendations are suggestions. They require human approval.
- The greater the consequence, the more conservative the action.
- If evidence is medium or low, prefer collect-more-evidence or a reversible next step.

Output a structured recommendation only.
```

---

## Stage 5 - Validate

**Goal:** Apply the trust framework before the recommendation can influence an engineering decision.

```
Validate the diagnosis against the trust framework. Do NOT expand the investigation unless a trust gate fails.

## Stage 4 recommendation (approved for review)
{{STAGE_4_OUTPUT}}

## Evidence bundle (source of truth)
{{EVIDENCE_JSON}}

## Trust summary
{{TRUST_SUMMARY}}

## Trust gates
1. Confidence — does the quality of evidence support the recommendation?
2. Explainability — can an engineer see why this recommendation was produced?
3. Evidence traceability — does every important conclusion connect to a verifiable source in the bundle?
4. Reproducibility — can another engineer recreate the reported condition?
5. Human approval — is the action still in "AI suggests → engineer reviews → engineer approves → system acts"?

## Your task
1. Pass or fail each gate, with one sentence each.
2. List any conclusion that is not traceable to the bundle (those must be dropped or marked unknown).
3. Final verdict: approve-for-engineer-review, request-more-evidence, or reject-as-unsupported.
4. One-paragraph summary an engineer can paste into a work item, including the primary category and the recommended next action.
5. Explicit reminder: do not execute the next action until an engineer approves it.

Do NOT commit changes. Do NOT open production tickets automatically. Present results for human review.
```

---

## Placeholder reference

`Generate-DiagnosticPrompts.ps1` substitutes these tokens when building `ai-prompts/{id}-prompts.md`:

| Token | Source |
|-------|--------|
| `{{EVIDENCE_JSON}}` | Normalized failure evidence bundle (optionally a single failure) |
| `{{TRUST_SUMMARY}}` | Computed evidence score, band, present/missing sources |
| `{{CORRELATION_SUMMARY}}` | Build, commit, environment, dependencies, changed files |
| `{{STAGE_1_OUTPUT}}` | Human pastes Stage 1 assistant output before Stage 2 |
| `{{STAGE_2_OUTPUT}}` | Human pastes Stage 2 assistant output before Stage 3 |
| `{{STAGE_3_OUTPUT}}` | Human pastes Stage 3 assistant output before Stage 4 |
| `{{STAGE_4_OUTPUT}}` | Human pastes Stage 4 assistant output before Stage 5 |
