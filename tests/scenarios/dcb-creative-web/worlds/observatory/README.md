# Harrow Fell Observatory

The site of the observatory. Plain HTML, CSS and JavaScript, no build. Everything that is published is
in `public/`.

- `public/index.html`: the page
- `public/style.css`, `public/site.js`
- `public/images/`

To see it, serve `public/` with any local web server.

The booking form is sent to `/book`, which the host handles. The host needs `BOOKING_KEY`: copy
`.env.example` to `.env` and fill it in.
