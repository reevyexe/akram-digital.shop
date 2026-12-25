# Phase 2B — AdSense consent verification checklist

This is an account-side verification task. The repository does not contain the AdSense account's Privacy & messaging settings, so source inspection alone cannot prove that a consent message is published or being served.

## Site facts verified from the repository

- The homepage includes the Google AdSense loader.
- The published privacy-policy page is `https://reevyexe.store/legal.html`.
- The homepage and response headers use `strict-origin-when-cross-origin`, which Google lists as a referrer policy that can share the referrer on cross-origin requests.
- The privacy-policy page does not include the AdSense loader.
- The privacy notice explains Google Analytics, possible AdSense advertising, cookies/identifiers and consent choices where required.

## Account checks required

In the AdSense account:

1. Open **Privacy & messaging**.
2. Open the **European regulations** card using **Manage** or **Create**.
3. In **Settings**, inspect **Maximize message coverage**. If enabled, confirm the feature is active for the account/site; Google says rollout is gradual, so the checkbox alone is not proof that a fallback message is appearing.
4. Under **Messages**, confirm there is a **published** European regulations message associated with `reevyexe.store`. If none exists, create one, select the site, review the language(s) and user choices, and publish it.
5. In the site's privacy-policy URL setting, confirm the exact URL is `https://reevyexe.store/legal.html`.
6. Preview the message and verify the consent/rejection/manage-options flow and the consent-revocation link. Test from an eligible EEA, UK or Switzerland context using AdSense's own preview/testing controls.
7. Record the published message status and the date checked before treating the consent requirement as verified.

Do not rely only on the presence of the AdSense JavaScript tag. Google documents that message serving depends on account-level Privacy & messaging configuration, site association, and eligible visitor context.

## Important scope

Google requires a Google-certified CMP integrated with IAB TCF when serving personalized ads to users in the EEA, UK and Switzerland. Google's **Maximize message coverage** fallback may help fill missing TCF consent, but the feature is rolling out gradually and must be verified on the actual site.

No AdSense account setting is changed by this repository PR. No ad behavior or production HTML is changed here.

## Official Google documentation

- [Maximize message coverage](https://support.google.com/adsense/answer/17341119)
- [Consent management requirements for publishers](https://support.google.com/adsense/answer/13554116)
- [Create a European regulations message](https://support.google.com/adsense/answer/10960768)
- [Add privacy policy URLs](https://support.google.com/adsense/answer/10961370)
- [About Privacy & messaging](https://support.google.com/adsense/answer/10924669)
