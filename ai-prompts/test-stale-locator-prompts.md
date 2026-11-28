# Failure Intelligence Prompt Chain: test-stale-locator

Generated from bundle collected at: 2026-09-04T16:04:44Z
Evidence source: failure-bundles/test-stale-locator.json
Failures in this chain: 1

Send each prompt below to your AI assistant in order, in the same conversation. The evidence bundle is included in Prompt 1.
AI suggests. The engineer reviews. The engineer approves. Only then should a system act.

---

# Trust summary (reference)

```
Evidence score: 100 / 100 (high)
Proceed to classification: true
Human approval required: true
Present: testResult, stackTrace, logs, screenshot, environment, build, commit, history
Missing: (none)
Not applicable: apiResponse, configuration, dependencies
History consulted: true
Similar prior failures: 1

Bands: high >= 80, medium >= 50, low < 50.
The score uses only applicable signals. A screenshot is not required for an API failure, and an API body is not required for a locator failure.
Low-scoring bundles should collect more evidence before classification.
```

# Correlation (reference)

```
Test -> Build -> Commit -> Environment -> Dependency -> Failure

Build: 2026.09.04.204  pipeline=storefront-e2e
Commit: e21aa90c77b14d2f9c8e0012ab33445566778899
Subject: Rename checkout primary CTA to Place order and use data-testid
Changed files: apps/storefront/src/checkout/CheckoutCta.tsx, apps/storefront/src/checkout/checkout.css
Environment keys: BUILD_DEFINITION, BUILD_ID, CI, STOREFRONT_URL
Dependencies: (none listed)
```

---

## PROMPT 1 - Stage 1 - Audit evidence

```
You are a senior quality engineer reviewing a failure-intelligence evidence bundle.
Do NOT classify the failure yet. Do NOT recommend a fix yet.

## Evidence bundle (source of truth)
{
  "collectedAt": "2026-09-04T16:04:44Z",
  "correlation": {
    "build": {
      "id": "2026.09.04.204",
      "pipeline": "storefront-e2e",
      "result": "failed",
      "sourceBranch": "main",
      "sourceVersion": "e21aa90c77b14d2f9c8e0012ab33445566778899"
    },
    "changedFiles": [
      "apps/storefront/src/checkout/CheckoutCta.tsx",
      "apps/storefront/src/checkout/checkout.css"
    ],
    "commit": {
      "author": "storefront-ui",
      "authoredAt": "2026-09-03T18:20:00Z",
      "branch": "main",
      "changedFiles": [
        "apps/storefront/src/checkout/CheckoutCta.tsx",
        "apps/storefront/src/checkout/checkout.css"
      ],
      "sha": "e21aa90c77b14d2f9c8e0012ab33445566778899",
      "subject": "Rename checkout primary CTA to Place order and use data-testid"
    },
    "configuration": "",
    "dependencies": [],
    "environment": {
      "BUILD_DEFINITION": "storefront-e2e",
      "BUILD_ID": "2026.09.04.204",
      "CI": "true",
      "STOREFRONT_URL": "https://storefront.staging.internal"
    }
  },
  "failures": [
    {
      "evidence": {
        "apiResponses": [],
        "logs": [
          {
            "excerpt": "Page has a visible button [data-testid=place-order] with label Place order. Selector #submit-btn matches no visible node.",
            "name": "error-context"
          },
          {
            "excerpt": "2026-09-04T16:04:11.002Z INFO  storefront.web started. NODE_ENV=staging\r\n2026-09-04T16:04:12.110Z INFO  GET /checkout 200\r\n2026-09-04T16:04:13.004Z INFO  GET /api/cart 200 items=2\r\n2026-09-04T16:04:14.221Z INFO  Rendered checkout CTA data-testid=place-order (legacy id submit-btn removed in storefront 6.4.0)\r\n2026-09-04T16:04:41.330Z WARN  No POST /api/orders observed during test window\r\n2026-09-04T16:04:44.000Z INFO  Test runner aborted after 30s timeout",
            "name": "execution.log",
            "path": "execution.log"
          }
        ],
        "screenshots": [
          {
            "name": "screenshot",
            "path": "test-results/checkout-submits-checkout-order/test-failed-1.png"
          }
        ]
      },
      "failure": {
        "message": "TimeoutError: locator.click: Timeout 30000ms exceeded.\nCall log:\n  - waiting for locator('#submit-btn')\n    - locator resolved to hidden <button id=\"place-order\" data-testid=\"place-order\">Place order</button>\n    - attempting click action\n    - waiting for element to be visible, enabled and stable",
        "stackTrace": "TimeoutError: locator.click: Timeout 30000ms exceeded.\n    at CheckoutPage.submit (/src/e2e/pages/checkout.page.ts:41:22)\n    at /src/e2e/checkout.spec.ts:28:5",
        "stderr": "",
        "stdout": "",
        "type": "PlaywrightError"
      },
      "id": "checkout-spec-submits-checkout-order",
      "test": {
        "attempt": 1,
        "classname": "chromium",
        "durationMs": 30112,
        "file": "e2e/checkout.spec.ts",
        "framework": "playwright",
        "name": "submits_checkout_order",
        "status": "timedOut",
        "suite": "checkout"
      }
    }
  ],
  "history": [
    {
      "category": "test",
      "changedFiles": [
        "e2e/pages/checkout.page.ts"
      ],
      "date": "2026-07-03T09:10:00Z",
      "id": "hist-2026-07-03-checkout-locator",
      "resolution": "Updated page object selector from #submit-btn to [data-testid='place-order']. Product behavior was correct.",
      "summary": "Playwright timeout waiting for #submit-btn after the storefront renamed the primary CTA.",
      "testName": "submits_checkout_order"
    }
  ],
  "historyConsulted": true,
  "id": "test-stale-locator",
  "run": {
    "errors": 0,
    "failures": 1,
    "skipped": 0,
    "tests": 1
  },
  "schemaVersion": "1.1",
  "sharedEvidence": {
    "apiResponses": [],
    "logs": []
  },
  "sources": [
    {
      "kind": "build",
      "path": "build.json"
    },
    {
      "kind": "environment",
      "path": "environment.json"
    },
    {
      "kind": "log",
      "path": "execution.log"
    },
    {
      "kind": "git",
      "path": "git-context.json"
    },
    {
      "kind": "playwright",
      "path": "playwright-report.json"
    },
    {
      "kind": "history",
      "path": "examples/history/similar-failures.json"
    }
  ],
  "trust": {
    "band": "high",
    "evidenceScore": 100,
    "humanApprovalRequired": true,
    "missingEvidence": [],
    "notApplicableEvidence": [
      "apiResponse",
      "configuration",
      "dependencies"
    ],
    "presentEvidence": [
      "testResult",
      "stackTrace",
      "logs",
      "screenshot",
      "environment",
      "build",
      "commit",
      "history"
    ],
    "proceedToClassification": true,
    "similarFailureCount": 1
  },
  "warnings": []
}

## Trust summary (computed, not an AI opinion)
Evidence score: 100 / 100 (high)
Proceed to classification: true
Human approval required: true
Present: testResult, stackTrace, logs, screenshot, environment, build, commit, history
Missing: (none)
Not applicable: apiResponse, configuration, dependencies
History consulted: true
Similar prior failures: 1

Bands: high >= 80, medium >= 50, low < 50.
The score uses only applicable signals. A screenshot is not required for an API failure, and an API body is not required for a locator failure.
Low-scoring bundles should collect more evidence before classification.

## Your task
1. Restate the failing test(s): name, suite/file, framework, and the failure message. Include run.tests and run.failures so an isolated failure is visible.
2. List evidence that is present and say what each item can actually prove.
3. List missing evidence from the trust summary and explain how each gap could change a later diagnosis.
4. List signals marked not applicable and accept them. A screenshot is not required for an API failure, and an API body is not required for a locator failure.
5. Score your own confidence in proceeding (high / medium / low) and justify it from evidence quality, not from the computed score alone.
6. Recommend either:
   - proceed to classification, or
   - stop and collect specific missing artifacts (name the files/sources).

Rules:
- Cite fields that exist in the bundle. If a fact is not in the bundle, say it is unknown.
- Do not invent stack frames, log lines, screenshots, or git history.
- History rows are prior cases that matched this run. Do not treat an unrelated row as evidence. If historyConsulted is false, say that prior cases were not consulted.
- Human approval is required before any later stage becomes an engineering action.

Output a structured evidence audit only.
```

## PROMPT 2 - Stage 2 - Classify

```
Based on the approved Stage 1 audit, classify the failure.
The evidence bundle from Stage 1 in this conversation is the source of truth. Do not assume a bundle that was not supplied there.

## Stage 1 audit (approved)
<paste Stage 1 assistant output here>

## Trust summary (computed, not an AI opinion)
Evidence score: 100 / 100 (high)
Proceed to classification: true
Human approval required: true
Present: testResult, stackTrace, logs, screenshot, environment, build, commit, history
Missing: (none)
Not applicable: apiResponse, configuration, dependencies
History consulted: true
Similar prior failures: 1

Bands: high >= 80, medium >= 50, low < 50.
The score uses only applicable signals. A screenshot is not required for an API failure, and an API body is not required for a locator failure.
Low-scoring bundles should collect more evidence before classification.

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
- If a locator or selector is missing while the product log shows a successful page render, prefer test.
- If the failing assertion is about a feature flag, appsettings value, or environment variable, prefer configuration.
- If the test host never started because an image pull or runner failed, prefer infrastructure.
- Do not invent evidence.

Output a structured classification only. Do NOT write a full root-cause narrative yet.
```

## PROMPT 3 - Stage 3 - Reason

```
Based on the approved Stage 2 classification, reason about the failure.
The evidence bundle from Stage 1 in this conversation is the source of truth.

## Stage 2 classification (approved)
<paste Stage 2 assistant output here>

## Correlation summary
Test -> Build -> Commit -> Environment -> Dependency -> Failure

Build: 2026.09.04.204  pipeline=storefront-e2e
Commit: e21aa90c77b14d2f9c8e0012ab33445566778899
Subject: Rename checkout primary CTA to Place order and use data-testid
Changed files: apps/storefront/src/checkout/CheckoutCta.tsx, apps/storefront/src/checkout/checkout.css
Environment keys: BUILD_DEFINITION, BUILD_ID, CI, STOREFRONT_URL
Dependencies: (none listed)

## Your task
Answer each question using cited evidence. If unknown, say unknown.
1. What changed? (commit subject, changed files, config, dependency versions)
2. What failed? (test, API, selector, connection, assertion)
3. Where did it fail? (file, line, service, host)
4. Has this happened before? Use only history entries in the bundle. If historyConsulted is false, say history was not consulted. If similarFailureCount is 0, say no matching prior failure was found.
5. Which evidence supports the leading hypothesis?
6. Which dependencies are involved?
7. What is the leading hypothesis in one paragraph?
8. What is the strongest alternative hypothesis?

Rules:
- Every claim must point at a bundle field or quote a log or stack excerpt that is present.
- Distinguish correlation (a file changed in the same commit) from causation.
- Do not recommend an owner or a patch yet.

Output a structured reasoning memo only.
```

## PROMPT 4 - Stage 4 - Recommend

```
Based on the approved Stage 3 reasoning, recommend an investigation path.
The evidence bundle from Stage 1 in this conversation is the source of truth.

## Stage 3 reasoning (approved)
<paste Stage 3 assistant output here>

## Trust summary (computed, not an AI opinion)
Evidence score: 100 / 100 (high)
Proceed to classification: true
Human approval required: true
Present: testResult, stackTrace, logs, screenshot, environment, build, commit, history
Missing: (none)
Not applicable: apiResponse, configuration, dependencies
History consulted: true
Similar prior failures: 1

Bands: high >= 80, medium >= 50, low < 50.
The score uses only applicable signals. A screenshot is not required for an API failure, and an API body is not required for a locator failure.
Low-scoring bundles should collect more evidence before classification.

## Your task
Produce:
1. Suggested investigation path (ordered steps an engineer can follow today).
2. Relevant logs and fields to re-check (quote them; do not invent new ones).
3. Possible root cause (one sentence) labeled as hypothesis, not fact.
4. Reproduction steps that another engineer could run.
5. Suggested owner or team, with a reason grounded in the failing layer (test repo, product service, platform, vendor).
6. Recommended next action: one of fix-test, fix-product, fix-config, retry-environment, page-platform, collect-more-evidence.
7. What the system must NOT do automatically (no deploys, no force-pushes, no silently mutating tests).

Rules:
- Recommendations are suggestions. They require human approval.
- The greater the consequence, the more conservative the action.
- If evidence is medium or low, prefer collect-more-evidence or a reversible next step.

Output a structured recommendation only.
```

## PROMPT 5 - Stage 5 - Validate

```
Validate the diagnosis against the trust framework. Do NOT expand the investigation unless a trust gate fails.
The evidence bundle from Stage 1 in this conversation is the source of truth.

## Stage 4 recommendation (approved for review)
<paste Stage 4 assistant output here>

## Trust summary
Evidence score: 100 / 100 (high)
Proceed to classification: true
Human approval required: true
Present: testResult, stackTrace, logs, screenshot, environment, build, commit, history
Missing: (none)
Not applicable: apiResponse, configuration, dependencies
History consulted: true
Similar prior failures: 1

Bands: high >= 80, medium >= 50, low < 50.
The score uses only applicable signals. A screenshot is not required for an API failure, and an API body is not required for a locator failure.
Low-scoring bundles should collect more evidence before classification.

## Trust gates
1. Confidence — does the quality of evidence support the recommendation?
2. Explainability — can an engineer see why this recommendation was produced?
3. Evidence traceability — does every important conclusion connect to a verifiable source in the bundle?
4. Reproducibility — can another engineer recreate the reported condition?
5. Human approval — is the action still in "AI suggests, engineer reviews, engineer approves, system acts"?

## Your task
1. Pass or fail each gate, with one sentence each.
2. List any conclusion that is not traceable to the bundle (those must be dropped or marked unknown).
3. Choose a verdict: approve-for-engineer-review, request-more-evidence, or reject-as-unsupported.
4. End with one JSON object and no markdown fence, using this shape:
{"verdict":"approve-for-engineer-review","primaryCategory":"product","testName":"","failureId":"","summary":"","nextAction":"fix-product","changedFiles":[]}
primaryCategory is one of test, product, configuration, environment, infrastructure, dependency.
nextAction is one of fix-test, fix-product, fix-config, retry-environment, page-platform, collect-more-evidence.
summary is one paragraph an engineer can paste into a work item.
5. Explicit reminder: do not execute the next action until an engineer approves it.

Do NOT commit changes. Do NOT open production tickets automatically. Present results for human review.
```

