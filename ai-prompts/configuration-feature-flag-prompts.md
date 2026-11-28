# Failure Intelligence Prompt Chain: configuration-feature-flag

Generated from bundle collected at: 2026-09-04T18:05:03Z
Evidence source: failure-bundles/configuration-feature-flag.json
Failures in this chain: 1

Send each prompt below to your AI assistant in order, in the same conversation. The evidence bundle is included in Prompt 1.
AI suggests. The engineer reviews. The engineer approves. Only then should a system act.

---

# Trust summary (reference)

```
Evidence score: 100 / 100 (high)
Proceed to classification: true
Human approval required: true
Present: testResult, stackTrace, logs, environment, configuration, build, commit, history
Missing: (none)
Not applicable: screenshot, apiResponse, dependencies
History consulted: true
Similar prior failures: 1

Bands: high >= 80, medium >= 50, low < 50.
The score uses only applicable signals. A screenshot is not required for an API failure, and an API body is not required for a locator failure.
Low-scoring bundles should collect more evidence before classification.
```

# Correlation (reference)

```
Test -> Build -> Commit -> Environment -> Dependency -> Failure

Build: 2026.09.04.310  pipeline=storefront-ci
Commit: cc3100aa11bb22cc33dd44ee55ff6677889900ab
Subject: Disable express checkout in Staging while the payments flag rolls out
Changed files: src/storefront/appsettings.Staging.json
Environment keys: ASPNETCORE_ENVIRONMENT, BUILD_DEFINITION, BUILD_ID, CI, STOREFRONT_URL
Dependencies: (none listed)
```

---

## PROMPT 1 - Stage 1 - Audit evidence

```
You are a senior quality engineer reviewing a failure-intelligence evidence bundle.
Do NOT classify the failure yet. Do NOT recommend a fix yet.

## Evidence bundle (source of truth)
{
  "collectedAt": "2026-09-04T18:05:03Z",
  "correlation": {
    "build": {
      "id": "2026.09.04.310",
      "pipeline": "storefront-ci",
      "result": "failed",
      "sourceBranch": "main",
      "sourceVersion": "cc3100aa11bb22cc33dd44ee55ff6677889900ab"
    },
    "changedFiles": [
      "src/storefront/appsettings.Staging.json"
    ],
    "commit": {
      "author": "storefront-config",
      "authoredAt": "2026-09-04T17:40:00Z",
      "branch": "main",
      "changedFiles": "src/storefront/appsettings.Staging.json",
      "sha": "cc3100aa11bb22cc33dd44ee55ff6677889900ab",
      "subject": "Disable express checkout in Staging while the payments flag rolls out"
    },
    "configuration": {
      "featureFlags": {
        "EXPRESS_CHECKOUT": false
      },
      "source": "appsettings.Staging.json"
    },
    "dependencies": [],
    "environment": {
      "ASPNETCORE_ENVIRONMENT": "Staging",
      "BUILD_DEFINITION": "storefront-ci",
      "BUILD_ID": "2026.09.04.310",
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
            "excerpt": "2026-09-04T18:05:01.100Z INFO  storefront started. ASPNETCORE_ENVIRONMENT=Staging\r\n2026-09-04T18:05:01.400Z INFO  Loaded appsettings.Staging.json\r\n2026-09-04T18:05:02.010Z INFO  Feature flag EXPRESS_CHECKOUT=false\r\n2026-09-04T18:05:02.200Z ERROR CheckoutFlagTests expected the express checkout button and did not find it",
            "name": "execution.log",
            "path": "execution.log"
          }
        ],
        "screenshots": []
      },
      "failure": {
        "message": "Feature flag EXPRESS_CHECKOUT is false in appsettings.Staging.json. Expected the express checkout button to render.",
        "stackTrace": "Xunit.Sdk.XunitException: Feature flag EXPRESS_CHECKOUT is false in appsettings.Staging.json. Expected the express checkout button to render.\n   at Storefront.Tests.CheckoutFlagTests.renders_express_checkout() in /src/tests/Storefront.Tests/CheckoutFlagTests.cs:line 37",
        "stderr": "",
        "stdout": "[18:05:02] GET https://storefront.staging.internal/checkout\n[18:05:02] feature EXPRESS_CHECKOUT=false source=appsettings.Staging.json",
        "type": "Xunit.Sdk.XunitException"
      },
      "id": "storefront-tests-checkoutflagtests-renders-express-checkout",
      "test": {
        "classname": "Storefront.Tests.CheckoutFlagTests",
        "durationMs": 2000,
        "file": "junit.xml",
        "framework": "junit",
        "name": "renders_express_checkout",
        "status": "failed",
        "suite": "Storefront.Tests.CheckoutFlagTests"
      }
    }
  ],
  "history": [
    {
      "category": "configuration",
      "changedFiles": [
        "src/storefront/appsettings.Staging.json"
      ],
      "date": "2026-05-02T11:15:00Z",
      "id": "hist-2026-05-02-express-flag",
      "resolution": "Restored EXPRESS_CHECKOUT=true for Staging. No product code change.",
      "summary": "Express checkout was hidden because EXPRESS_CHECKOUT was false in Staging appsettings during a flag rollout.",
      "testName": "renders_express_checkout"
    }
  ],
  "historyConsulted": true,
  "id": "configuration-feature-flag",
  "run": {
    "errors": 0,
    "failures": 1,
    "skipped": 0,
    "tests": 2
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
      "kind": "configuration",
      "path": "configuration.json"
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
      "kind": "junit",
      "path": "junit.xml"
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
      "screenshot",
      "apiResponse",
      "dependencies"
    ],
    "presentEvidence": [
      "testResult",
      "stackTrace",
      "logs",
      "environment",
      "configuration",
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
Present: testResult, stackTrace, logs, environment, configuration, build, commit, history
Missing: (none)
Not applicable: screenshot, apiResponse, dependencies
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
Present: testResult, stackTrace, logs, environment, configuration, build, commit, history
Missing: (none)
Not applicable: screenshot, apiResponse, dependencies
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

Build: 2026.09.04.310  pipeline=storefront-ci
Commit: cc3100aa11bb22cc33dd44ee55ff6677889900ab
Subject: Disable express checkout in Staging while the payments flag rolls out
Changed files: src/storefront/appsettings.Staging.json
Environment keys: ASPNETCORE_ENVIRONMENT, BUILD_DEFINITION, BUILD_ID, CI, STOREFRONT_URL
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
Present: testResult, stackTrace, logs, environment, configuration, build, commit, history
Missing: (none)
Not applicable: screenshot, apiResponse, dependencies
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
Present: testResult, stackTrace, logs, environment, configuration, build, commit, history
Missing: (none)
Not applicable: screenshot, apiResponse, dependencies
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

