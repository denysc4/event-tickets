# Architecture decision records

One file per decision that is hard to reverse or worth explaining in an interview
(e.g. `with_lock` vs atomic `UPDATE`, signed QR tokens). These feed the README's
"Design decisions" section.

File: `NNNN-<slug>.md`, numbered in order. Written during `/et-spec` (or `/et-critique` when a
critic forces a decision) and linked from the feature's `spec.md`.

```md
# NNNN. <decision as a short sentence>

**Status:** proposed | accepted | superseded by NNNN
**Date:** YYYY-MM-DD
**Feature:** docs/features/NN-<slug>

## Context
<the forces at play, 2–5 sentences>

## Decision
<what we do>

## Alternatives
- <option> — <why not>

## Consequences
<what gets easier, what gets harder, what we must test>
```
