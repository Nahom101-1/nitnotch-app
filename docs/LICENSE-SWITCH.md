# Switching NitNotch to a proprietary licence

**Done on 2026-12-13** at the owner's decision: `LICENSE` is the end-user licence below,
`NOTICE` updated, source no longer published with releases.

NitNotch began as a fork of Boring Notch (GPL-3.0). It has since been rewritten file by file
(see `OWNERSHIP.md`):
- No source file carries an upstream author's header.
- Of the long, distinctive lines in Boring Notch, **5.1 %** of NitNotch's long lines still match
  one verbatim. They're generic declarations (`@Published var songDuration: TimeInterval = 0`,
  `override func mouseDown(with event: NSEvent) {`) and one-line settings toggles.
- Every third-party package is under a permissive licence (MIT, BSD), listed in
  `THIRD_PARTY_LICENSES`. The MPL-licensed `CGSSpace` has been replaced.

**This is not legal advice.** Whether what remains still makes NitNotch a derivative work
of Boring Notch is a legal question. Have a lawyer review this file, `OWNERSHIP.md` and the
history (the `independence` branch keeps the full fork history) before the steps below.

## The switch (once approved)

1. **Replace `LICENSE`** with the end-user licence below (fill in the name and jurisdiction).
2. **Replace `NOTICE`** with:
   ```
   NitNotch
   Copyright © 2026 Nahom Berhane Admasu. All rights reserved.

   Third-party components and their licences are listed in THIRD_PARTY_LICENSES.
   ```
3. **Stop publishing source:**
   - remove the `git archive` step from `scripts/release.sh`, and the source zip from
     `.github/workflows/release.yml`, the releases repo and the website;
   - remove the source link in the site footer (`site/index.html`) and the README.
4. **Builds already released under GPL-3.0 stay GPL-3.0** for whoever has them; that can't be
   withdrawn. Only new versions are under the new licence. Leave the old source zips on the
   releases already published.
5. **Update:**
   - the About page in settings, the website footer and the README to "© 2026 … All rights
     reserved";
   - `docs/OWNERSHIP.md` to note the switch date.

## Draft end-user licence (for review)

```
NITNOTCH END-USER LICENCE AGREEMENT

Copyright © 2026 [Name]. All rights reserved.

1. Licence. Subject to this agreement and payment of the applicable fee (or during a free
   trial), you are granted a non-exclusive, non-transferable licence to install and use
   NitNotch on up to three Mac computers that you own or control, for your own use.

2. Restrictions. You may not: copy NitNotch except as needed to install it; modify,
   translate, adapt or create derivative works of it; reverse engineer, decompile or
   disassemble it except where the law expressly permits this despite this restriction;
   rent, lease, lend, sell, redistribute or sublicense it; or remove any notices.

3. Subscription and trial. A subscription renews yearly until cancelled. When a trial or
   subscription ends, NitNotch may stop working until a subscription is active. Payments
   and refunds are handled by our payment provider, Polar, under its terms.

4. Ownership. NitNotch is licensed, not sold. All rights not expressly granted are reserved.

5. Third-party components. NitNotch includes open-source components under their own
   licences, listed in THIRD_PARTY_LICENSES; those licences govern those components.

6. Privacy. NitNotch keeps your music, files and calendar on your Mac. If you agree to it,
   it sends an anonymous daily count of features used. See the privacy notice on the website.

7. Updates. NitNotch may check for and install updates. Updates are covered by this agreement.

8. No warranty. NitNotch is provided "as is", without warranty of any kind, to the extent
   permitted by law.

9. Limitation of liability. To the extent permitted by law, we are not liable for any
   indirect, incidental or consequential damages, and our total liability is limited to the
   amount you paid for NitNotch in the twelve months before the claim.

10. Termination. This licence ends automatically if you breach it. You must then stop using
    NitNotch and delete it.

11. Consumer rights. Nothing in this agreement limits rights you have as a consumer that
    cannot be limited by contract.

12. Law. This agreement is governed by the laws of [jurisdiction].
```
