# Security

Samantha can read the screen and control the Mac, so please report problems privately. Use **Report a vulnerability** in this repository's **Security** tab, not a public issue.

Reports that matter most:

- Any way to run a risky action without the question it should ask, or to answer a question for you, such as one about deleting or paying, without your own spoken or typed yes, a click, or on another device your passkey checking that it's you
- Text on a web page, in a message or in another app that gets an action approved
- The AI reading, picturing or acting in an app she never looks at: password managers and the apps excluded in Settings
- A password field being read or filled
- A character's file that changes more than style: what needs a yes, the permissions, the AI connection or the shortcut
- API keys, sign-ins, history, notes or anything else leaving the Mac beyond what the README's [Privacy](README.md#privacy) lists, or going anywhere it doesn't list
- Anyone reaching the Mac without a passkey added at the Mac, or the Mac's password leaving it
- A speech model download accepted without matching its pinned checksum
- A release whose signing certificate doesn't match [Support/release-certificate.pem](Support/release-certificate.pem)

Fixes go into the latest release, so please check your report against it.
