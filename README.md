# AI Failure Intelligence

AI-assisted toolkit that turns CI test failures into evidence-backed diagnoses — without treating every red test as a product defect.

Works with JUnit XML and Playwright JSON reports out of the box. Environment, build, git, dependency, and log sidecars attach to the same bundle so an assistant can classify, reason, and recommend with human checkpoints.

Companion to [AI-Based Automated Test Generation](https://github.com/brinda-pradeep/ai-based-automated-test-generation): that project accelerates test *creation* inside an existing framework; this one accelerates failure *understanding* after execution.

## Problem statement

Automation can execute thousands of tests in CI. Knowing *which* tests failed is no longer enough. A test can fail because the test is wrong, the product is wrong, configuration drifted, an environment is unhealthy, infrastructure is down, or a dependency did not respond.

Generic AI assistants only partially solve this. Asked to "why did this fail?", they often guess from the assertion message alone: they invent a root cause, skip competing categories, drop traceability to logs and commits, and imply an action that was never approved. That output looks like diagnosis while sending engineers down the wrong path.

## Innovation

This project introduces an evidence-first workflow that transforms heterogeneous CI artifacts into a reviewable diagnosis. Two things make the difference:

1. **A common diagnostic context.** Before any model is asked to classify anything, the toolkit collects test results, logs, stack traces, screenshots, API responses, environment, configuration, build, commit, and dependency data, then correlates them as Test → Build → Commit → Environment → Dependency → Failure.

2. **A staged prompt chain with human checkpoints and a trust gate.** The work is split into audit, classify, reason, recommend, and validate. Each stage produces a small reviewable artifact. AI suggests; the engineer reviews; the engineer approves; only then should a system act.

The assistant is required to cite evidence that already exists. Missing evidence is a first-class result, not a gap to hallucinate through. Signals that cannot apply to the failure (a screenshot on an API test, an API body on a locator failure) are marked not applicable and do not lower the score.

## Repository structure

```
ai-failure-intelligence
├── README.md
├── schema
│   ├── failure-evidence.schema.json   Normalized bundle contract (1.1)
│   └── diagnosis.schema.json          Approved Stage 5 verdict
├── scripts
│   ├── Get-FailureEvidence.ps1        Collect, normalize, correlate, score
│   ├── Generate-DiagnosticPrompts.ps1 Build the staged prompt chain
│   ├── Save-DiagnosisHistory.ps1      Record an engineer-approved verdict
│   ├── Update-ExampleBundles.ps1      Regenerate the committed fixtures
│   ├── _Common.ps1                    Shared helpers
│   └── _Json.ps1                      Stable JSON writer
├── prompts
│   └── failure-intelligence-prompts.md
├── examples
│   ├── product-api-500/               Product failure (HTTP 500 + null reference)
│   ├── test-stale-locator/            Test failure (Playwright selector)
│   ├── environment-service-down/      Environment failure (TCP timeout)
│   ├── configuration-feature-flag/    Configuration failure (feature flag)
│   ├── infrastructure-runner-offline/ Infrastructure failure (image pull)
│   ├── history/similar-failures.json  Opt-in prior cases
│   ├── manifest.json                  Fixture timestamps
│   └── sample-failure-evidence.json   Copy of the product-api-500 bundle
├── failure-bundles                    Evidence JSON generated from the examples
└── ai-prompts                         Prompt chains generated from those bundles
```

```mermaid
flowchart LR
  artifacts[CI artifacts] --> collect[Collect and normalize]
  collect --> score[Score applicable evidence]
  score --> prompts[Staged prompt chain]
  prompts --> review[Engineer review]
  review --> history[Approved history]
```

## Failure categories

| Category | Typical signals |
|----------|-----------------|
| Test | Invalid assertion, bad data, sync issues, outdated locator, wrong assumption |
| Product | Functional defect, regression, unexpected behavior, API / integration failure |
| Configuration | Wrong env vars, invalid config, version mismatch, feature flags, missing setup |
| Environment | Network instability, service unavailability, resource exhaustion |
| Infrastructure | CI runner, image pull, platform outage, shared-cluster failure |
| Dependency | Downstream or external service failure |

## Prerequisites

- PowerShell 5.1 or later (Windows PowerShell or PowerShell 7+)
- Failure artifacts from CI (JUnit XML and/or Playwright JSON). Network access is not required for the offline examples.
- An AI coding assistant: GitHub Copilot Chat, Claude Code, Cursor, or any chat assistant

## Quick start

```powershell
# 1. Collect artifacts, normalize them, correlate context, and score evidence.
#    History is opt-in. Only rows that match this run are attached.
.\scripts\Get-FailureEvidence.ps1 -ArtifactPath .\examples\product-api-500 -HistoryPath .\examples\history\similar-failures.json -SaveToFile
#   -> failure-bundles/product-api-500.json

# 2. Build the staged diagnostic prompt chain.
#    The evidence JSON is included in Prompt 1. Later prompts refer back to it.
.\scripts\Generate-DiagnosticPrompts.ps1 -EvidencePath .\failure-bundles\product-api-500.json
#   -> ai-prompts/product-api-500-prompts.md

# 3. Open the prompt file and send the prompts to your AI assistant in order,
#    in the same conversation:
#       PROMPT 1 audit evidence   -> confirm the bundle is strong enough
#       PROMPT 2 classify         -> confirm test vs product vs env / ...
#       PROMPT 3 reason           -> confirm the causal story and citations
#       PROMPT 4 recommend        -> confirm next action and owner
#       PROMPT 5 validate         -> trust gates; engineer approves or rejects

# 4. Do not execute the recommended action until a human approves it.
#    After approval, record the Stage 5 JSON:
.\scripts\Save-DiagnosisHistory.ps1 -DiagnosisPath .\diagnosis.json -HistoryPath .\team-history.json -Approve
```

No artifacts to collect? Start at step 2 with the committed sample:

```powershell
.\scripts\Generate-DiagnosticPrompts.ps1 -EvidencePath .\examples\sample-failure-evidence.json
```

The other offline cases are `test-stale-locator`, `environment-service-down`, `configuration-feature-flag`, and `infrastructure-runner-offline`. Regenerate every committed bundle with:

```powershell
.\scripts\Update-ExampleBundles.ps1
```

Point `-ArtifactPath` at a CI drop folder that contains `*.xml` / Playwright JSON plus optional sidecars:

| File | Role |
|------|------|
| `*.xml` | JUnit / xUnit-style results |
| `playwright-report.json` (or any JSON with `suites`) | Playwright report |
| `execution.log` | Application or runner log excerpt |
| `environment.json` | CI / runtime environment |
| `configuration.json` | Explicit configuration dump (optional) |
| `build.json` | Pipeline / build identity |
| `git-context.json` | Commit, subject, changed files (or pass `-GitPath`) |
| `dependencies.json` | Downstream service health |
| `api-response.json` | Captured HTTP request/response |
| `*.png`, `*.jpg`, `*.jpeg`, `*.webp`, `*.gif` | Screenshot files from the drop |
| `similar-failures.json` or `history.json` | Prior cases found in the drop itself |

Optional live git correlation uses `build.json` `sourceVersion` when that property is set, and falls back to HEAD only when that commit is not in the clone:

```powershell
.\scripts\Get-FailureEvidence.ps1 -ArtifactPath C:\ci\drop -GitPath C:\repos\my-service -SaveToFile
```

`-HistoryPath` is never assumed. Omit it when you do not want prior cases in the bundle.

```powershell
.\scripts\Get-FailureEvidence.ps1 -ArtifactPath C:\ci\drop -HistoryPath .\examples\history\similar-failures.json -SaveToFile
```

A bundle below the classification gate does not generate prompts unless you pass `-Force`. Pass `-Stage1Path` through `-Stage4Path` when you already have approved stage text to embed.

## How it works

### 1. Collect

`Get-FailureEvidence.ps1` gathers failed test cases from JUnit or Playwright output and attaches logs, screenshots (paths), API responses, environment, configuration, build, commit, and dependency sidecars from the same folder. A shared log, screenshot, or API capture is attached to a failure only when that failure is named in it, or when the drop contains a single failure. Anything that cannot be attributed stays on `sharedEvidence`. Playwright screenshots are also taken from report attachments. Parse errors are reported. Secret-like environment values and tokens in logs are redacted before they are written.

### 2. Normalize

Every source is written into one framework-neutral JSON document (`schema/failure-evidence.schema.json`, version 1.1). Downstream prompts never need to know whether the runner was Playwright, NUnit-via-JUnit, or something else. The bundle also records how many tests ran, failed, errored, and were skipped, so an isolated failure stays visible.

### 3. Correlate

The bundle links Test → Build → Commit → Environment → Dependency → Failure, including changed files when git context is available. When `-GitPath` is set, the commit is the build's `sourceVersion`, not whatever HEAD happens to be. Historical failures are attached only when history was requested and a row matches the test name or a changed file.

### 4. Score trust

Evidence completeness is scored before any classification. The denominator includes only signals that apply to this failure.

| Band | Score | Meaning |
|------|-------|---------|
| High | 80–100 | Bundle is strong enough to classify |
| Medium | 50–79 | Classify with caution; missing sources are called out |
| Low | 0–49 | Collect more evidence before classification |

Human approval is always required. A high score is not permission to act. `notApplicableEvidence` lists signals that were excluded, such as a screenshot for an API failure.

### 5. Generate through a staged prompt chain

`Generate-DiagnosticPrompts.ps1` fills templates from `prompts/failure-intelligence-prompts.md`:

1. **Audit evidence** — what is present, what is missing, whether to proceed. This prompt contains the bundle.
2. **Classify** — one primary category plus competing alternatives.
3. **Reason** — what changed, where it failed, prior similar cases, supporting evidence.
4. **Recommend** — investigation path, reproduction, owner, next action.
5. **Validate** — trust gates, then a JSON verdict an engineer can approve.

Send the prompts in order in the same conversation. Stages 2–5 refer back to the bundle from Prompt 1.

### 6. Review and refine

Each stage is a checkpoint. The greater the consequence of the recommended action, the stronger the human oversight should be. `Save-DiagnosisHistory.ps1` writes a history row only when the verdict is `approve-for-engineer-review` and the engineer passes `-Approve`.

## Trust framework

| Principle | What it means here |
|-----------|-------------------|
| Confidence | Score reflects applicable evidence, not model eloquence |
| Explainability | Every stage must show why the conclusion follows |
| Evidence traceability | Conclusions cite logs, stacks, commits, config, or history in the bundle |
| Reproducibility | Recommendations include steps another engineer can run |
| Human approval | AI suggests → engineer reviews → engineer approves → system acts |

## Tests

```powershell
Install-Module Pester -MinimumVersion 5.5.0 -Scope CurrentUser -Force
Invoke-Pester -Path .\tests
```

The suite checks history matching, evidence attribution, redaction, the low-score gate, fixture stability, and approved-history writes. GitHub Actions runs it on Windows and Ubuntu.

## Closed-loop quality engineering

Failure intelligence is one loop in a larger system: test intent → intelligent automation → CI execution → failure intelligence → agent-assisted diagnostics → engineer decision → organizational knowledge. Outcomes of an investigated failure should improve future tests and future diagnoses.

This repository implements the failure-intelligence segment of that loop. Test-intent automation lives in the companion project linked above.

---

The goal is not to remove engineers from the quality process. Automation executes, AI interprets, agents can investigate, and engineers remain responsible for the decision.
