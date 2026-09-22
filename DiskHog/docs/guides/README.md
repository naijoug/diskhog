# Guides

Choose the document that matches the task. New contributors can use the optional reading order in [Onboarding](./onboarding.md).

## Task Navigation

| Task | Maintained reference |
|---|---|
| Set up a checkout | [Onboarding](./onboarding.md) |
| Locate files or build the app | [Project Structure](../PROJECT_STRUCTURE.md), [Quick Reference](../QUICK_REFERENCE.md) |
| Understand service ownership and runtime flow | [Architecture](./architecture.md) |
| Select development or manual release checks | [Testing Guide](../TESTING_GUIDE.md) |
| Diagnose Full Disk Access | [Permission Detection](../PERMISSION_DETECTION.md), [Distribution Model](../SANDBOX_AND_PERMISSIONS.md) |
| Build a local DMG or troubleshoot packaging | [Build and Packaging](../BUILD_README.md) |
| Sign, notarize, or validate a distribution build | [Release Process](../BUILD_CONFIGURATION.md#release-process), [Distribution Checklist](../DISTRIBUTION_CHECKLIST.md) |
| Inspect recent validation evidence | [September 22 review fixes](../validation/2026-09-22-review-fixes.md), [September 20 release validation](../plans/2026-09-20-functional-release-validation.md) |

## Documentation Status

- **Maintained guides** describe the current implementation and workflow. If code and a guide differ, inspect the code and correct the affected description; do not change behavior merely to match an old claim.
- **Historical records** preserve earlier decisions, examples, and results. The original MVP [requirements](../../../.kiro/specs/diskhog/requirements.md), [design](../../../.kiro/specs/diskhog/design.md), and [tasks](../../../.kiro/specs/diskhog/tasks.md), plus [setup notes](../.project-setup.md), [optimization summary](../OPTIMIZATION_SUMMARY.md), and [Task 21 summary](../TASK_21_SUMMARY.md), are historical. Their paths, commands, and completion statements may no longer describe the current checkout.
- **Plans** describe scoped work. [Review remediation](../plans/2026-04-20-review-remediation-plan.md) is a historical record; [release distribution](../plans/2026-04-29-release-distribution-pipeline.md) has a signed local candidate recorded, with notarization and clean-account acceptance still incomplete; [UI redesign](../plans/2026-07-02-ui-redesign-implementation.md) remains a proposal in this checkout. Plan constraints apply when that work is requested, not to unrelated changes.

When updating a plan or recording results, include its status, scope, verification date, and supporting code or test evidence. Mark work complete only when its acceptance criteria are met. Link to the maintained replacement for superseded instructions and preserve the original date of historical results.

## Maintenance

Keep command working directories explicit. Repository commands use the repository root; source paths within a module map should declare their base. Put detailed signing and notarization steps in `BUILD_CONFIGURATION.md` and link to them from other guides. Update only pages affected by a change, and verify local links, anchors, code paths, and command targets when editing documentation.
