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

The assistant is required to cite evidence that already exists. Missing evidence is a first-class result, not a gap to hallucinate through.

## Repository structure

```
ai-failure-intelligence
├── README.md
├── architecture
│   └── architecture-diagram.png
├── schema
│   └── failure-evidence.schema.json   Normalized bundle contract
├── scripts
│   ├── Get-FailureEvidence.ps1        Collect, normalize, correlate, score
│   ├── Generate-DiagnosticPrompts.ps1 Build the staged prompt chain
│   └── _Json.ps1                      Shared JSON writer (Windows PowerShell 5.1)
├── prompts
│   └── failure-intelligence-prompts.md
├── examples
│   ├── product-api-timeout/           Product-leaning failure (500 + NRE)
│   ├── test-stale-locator/            Test-leaning failure (Playwright selector)
│   ├── environment-service-down/      Environment-leaning failure (TCP timeout)
│   ├── history/similar-failures.json  Prior cases for "has this happened before?"
│   └── sample-failure-evidence.json   Copy of the product-api-timeout bundle
├── failure-bundles                    Reference evidence JSON from the examples
│   ├── product-api-timeout.json
│   ├── test-stale-locator.json
│   └── environment-service-down.json
└── ai-prompts                         Reference prompt chains from the examples
    ├── product-api-timeout-prompts.md
    ├── test-stale-locator-prompts.md
    └── environment-service-down-prompts.md
```

![Failure intelligence pipeline](architecture/architecture-diagram.png)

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
# 1. Collect artifacts, normalize them, correlate context, and score evidence
.\scripts\Get-FailureEvidence.ps1 -ArtifactPath .\examples\product-api-timeout -SaveToFile
#   -> failure-bundles/product-api-timeout.json

# 2. Build the staged diagnostic prompt chain
.\scripts\Generate-DiagnosticPrompts.ps1 -EvidencePath .\failure-bundles\product-api-timeout.json
#   -> ai-prompts/product-api-timeout-prompts.md

# 3. Open the prompt file and send the prompts to your AI assistant in order:
#       PROMPT 1 audit evidence   -> confirm the bundle is strong enough
#       PROMPT 2 classify         -> confirm test vs product vs env / ...
#       PROMPT 3 reason           -> confirm the causal story and citations
#       PROMPT 4 recommend        -> confirm next action and owner
#       PROMPT 5 validate         -> trust gates; engineer approves or rejects

# 4. Do not execute the recommended action until a human approves it.
```

No artifacts to collect? Start at step 2 with the committed sample:

```powershell
.\scripts\Generate-DiagnosticPrompts.ps1 -EvidencePath .\examples\sample-failure-evidence.json
```

Try the other offline cases the same way:

```powershell
.\scripts\Get-FailureEvidence.ps1 -ArtifactPath .\examples\test-stale-locator -SaveToFile
.\scripts\Get-FailureEvidence.ps1 -ArtifactPath .\examples\environment-service-down -SaveToFile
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

Optional live git correlation:

```powershell
.\scripts\Get-FailureEvidence.ps1 -ArtifactPath C:\ci\drop -GitPath C:\repos\my-service -SaveToFile
```

Optional history file (defaults to `examples/history/similar-failures.json` when present):

```powershell
.\scripts\Get-FailureEvidence.ps1 -ArtifactPath C:\ci\drop -HistoryPath .\examples\history\similar-failures.json -SaveToFile
```

## How it works

### 1. Collect

`Get-FailureEvidence.ps1` gathers failed test cases from JUnit or Playwright output and attaches logs, screenshots (paths), API responses, environment, configuration, build, commit, and dependency sidecars from the same folder.

### 2. Normalize

Every source is written into one framework-neutral JSON document (`schema/failure-evidence.schema.json`). Downstream prompts never need to know whether the runner was Playwright, NUnit-via-JUnit, or something else.

### 3. Correlate

The bundle links Test → Build → Commit → Environment → Dependency → Failure, including changed files when git context is available. Historical failures are attached so the later reasoning stage can ask "has this happened before?"

### 4. Score trust

Evidence completeness is scored before any classification:

| Band | Score | Meaning |
|------|-------|---------|
| High | 80–100 | Bundle is strong enough to classify |
| Medium | 50–79 | Classify with caution; missing sources are called out |
| Low | 0–49 | Collect more evidence before classification |

Human approval is always required. A high score is not permission to act.

### 5. Generate through a staged prompt chain

`Generate-DiagnosticPrompts.ps1` fills templates from `prompts/failure-intelligence-prompts.md`:

1. **Audit evidence** — what is present, what is missing, whether to proceed.
2. **Classify** — one primary category plus competing alternatives.
3. **Reason** — what changed, where it failed, prior similar cases, supporting evidence.
4. **Recommend** — investigation path, reproduction, owner, next action.
5. **Validate** — confidence, explainability, traceability, reproducibility, human approval.

### 6. Review and refine

Each stage is a checkpoint. The greater the consequence of the recommended action, the stronger the human oversight should be.

## Trust framework

| Principle | What it means here |
|-----------|-------------------|
| Confidence | Score reflects evidence quality, not model eloquence |
| Explainability | Every stage must show why the conclusion follows |
| Evidence traceability | Conclusions cite logs, stacks, commits, config, or history in the bundle |
| Reproducibility | Recommendations include steps another engineer can run |
| Human approval | AI suggests → engineer reviews → engineer approves → system acts |

## Closed-loop quality engineering

Failure intelligence is one loop in a larger system: test intent → intelligent automation → CI execution → failure intelligence → agent-assisted diagnostics → engineer decision → organizational knowledge. Outcomes of an investigated failure should improve future tests and future diagnoses.

This repository implements the failure-intelligence segment of that loop. Test-intent automation lives in the companion project linked above.

---

The goal is not to remove engineers from the quality process. Automation executes, AI interprets, agents can investigate, and engineers remain responsible for the decision.
