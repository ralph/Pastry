# Status inquiry for 0.1.1, drafted 2026-11-30

Not sent yet. Send it from <https://developer.apple.com/contact/app-store/>,
signed in as the account holder.

There is no status topic on that form. "I would like to..." offers exactly
these, and nothing else:

| Option | Fits? |
| --- | --- |
| appeal an app rejection or app removal | No. The rejection was answered, not appealed, and its submission is cancelled. |
| re-instate a terminated developer program | No. |
| request an expedited app review | No. Rationed for critical fixes and time-sensitive events. |
| ask a technical question about my app | No. That is for the app's implementation, not its review state. |
| **ask about using App Store Connect** | **Closest honest fit.** The question is why a submission sits in a state it should have left. |
| suggest a guideline change | No. |
| report an app | No. |

Pick **ask about using App Store Connect**. Every option on that page reaches
the App Review team, so the topic steers the triage rather than the
destination.

If that goes nowhere, Apple Developer Support
(<https://developer.apple.com/contact/>) is the other desk, and arguably the
better-matched one for "is this stuck".

This is a status inquiry, deliberately **not** an expedited review request.
Apple rations expedited reviews for critical bug fixes and time-sensitive
events, and 0.1.1 of a free utility is neither.

Keep the body plain ASCII. Apple's Resolution Center rejected a 4,367
character reply with six em dashes as `ENTITY_ERROR.ATTRIBUTE.INVALID`, and
the same opaque error had already appeared for a `shift-command` glyph in the
promotional text. The contact form is a different system, but there is nothing
to gain by testing it.

## The facts it rests on

| | |
| --- | --- |
| Submitted | 2026-11-19, 13:49:52 UTC |
| Waiting | 11 days, still `WAITING_FOR_REVIEW`, never entered review |
| Submission | `e8374a51-5697-4e24-be56-bd630ecb04cf`, item `READY_FOR_REVIEW` |
| Build | 12.1, `VALID`, not expired |
| Blockers | none; `asc validate` reports 0 blocking |

## Body to paste

```text
Hello,

A macOS submission has been sitting in Waiting for Review in App Store
Connect for eleven days and has never moved into review. I would like to know
whether that is expected, or whether something on the record needs attention.

App:        Pastry: Clipboard Manager
App ID:     6833662343
Bundle ID:  de.rvdh.Pastry
Platform:   macOS
Version:    0.1.1 (build 12.1)
Submission: e8374a51-5697-4e24-be56-bd630ecb04cf
Submitted:  19 November 2026, 13:49 UTC

There are no outstanding errors or warnings on the version, the build is valid
and has not expired, and the App Store Regulations and Permits declarations
are all complete.

Background, in case it is relevant: version 0.1.1 was first submitted on
12 November 2026 and was rejected on 13 November under Guideline 2.1,
Information Needed, asking for a screen recording and a description of the
app. I replied the same day with all of the requested information, attached a
screen recording to the App Review Information section, and added the same
information to the Notes field as the message asked. The resubmission on
19 November was held up only because two new regulatory declarations for
mainland China appeared on the App Information page that day; both have since
been answered.

I am not requesting an expedited review, and I am not appealing the earlier
rejection. I would only like to know whether the submission is progressing
normally.

Thank you.
```
