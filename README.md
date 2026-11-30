# rapiddesignagency.com

Marketing site for Rapid Design Agency: rapid website design and launch for small businesses. Built with Astro and published to GitHub Pages. Sister brand of MyHostAdvantage, sharing its layout and typography with its own palette.

| Command           | Action                                  |
| :---------------- | :-------------------------------------- |
| `npm install`     | Install dependencies                    |
| `npm run dev`     | Dev server at `localhost:4321`          |
| `npm run build`   | Build to `./dist/`                      |

- Content: `src/pages/index.astro` (reasons, packages, steps and FAQs are arrays at the top).
- Hero art: `src/components/LaunchArt.astro`. Icons: edit `public/favicon.svg` (keep `src/assets/logo.svg` in sync), then run `node scripts/make-icons.cjs`.
- Deploy: `.github/workflows/deploy.yml` publishes to GitHub Pages on push to `main`.

## Project inquiry form

`src/components/InquiryForm.astro` inserts into `rda_inquiries` in the shared Supabase project. The public key can insert but not read. A database trigger emails each inquiry through Resend from `notifications@digicomb.com`, with the visitor as reply-to.

Setup: run `supabase/migrations/001_rda_inquiries.sql` in the Supabase SQL Editor, then create the two Vault secrets listed in it.
