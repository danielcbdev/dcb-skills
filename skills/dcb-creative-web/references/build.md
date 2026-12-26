# Build

## Before the first file

- **Technology.** The one of the project, with its conventions. In an empty folder, what the user names, otherwise plain HTML, CSS and JavaScript. The simplest technique that gives the effect wins. A new dependency needs a reason and a compatible license.
- **What must be kept,** in a redesign: content, brand, addresses, titles and descriptions for search engines, content system, forms, integrations, statistics and accessibility, as far as the project has them. Write the list. Ask what the user wants intact only if nothing says it. An address that changes goes to the redirect configuration of the project, or to Pending in the record when there is none.
- **The state before.** Take captures of the present pages, on desktop and at phone size. They are the "before" of the delivery, and in `elevate` the proof that the rest did not change.

## Elevate

Everything outside the named part stays. Before you change a style or a component, look for where else it is used. If it is shared, add one for this part and leave the common one as it is. Before you deliver, go through the list of changed files and undo your own changes that are outside.

A behavior that was not asked for, such as a gesture or a hold on the Back button, is where things break. Offer it.

## Order of work

1. **The finished page, still.** All the content, headings and actions in HTML, styled, at phone size and on desktop. It works without scripts, without WebGL and without a mouse.
2. **The main passage.** Get it right before you start another one.
3. **The other passages and the small responses.**

A text that only a script writes is missing when the script fails. If a script calculates or draws something, the HTML holds the static version of it.

## Phone

Decide the composition again; do not shrink the desktop one. What comes first, which crop, what the passage does in a tall and narrow frame, what is left out. The idea is the same.

- No sideways scroll at 320 pixels.
- Touch areas of at least 44 pixels, and nothing essential only on hover.
- A horizontal gesture lets the vertical scroll pass (`touch-action: pan-y`), and has a button that does the same.

## Everyone can use it

- Ordinary scroll, menu, direct links and Back work. No sequence is compulsory. A link into a sticky scene needs a mark at its height in the tall block, not inside the scene.
- Focus is always visible. What opens takes the focus; what closes gives it back to the control that opened it. If closing also goes back in the history, give the focus back after that step, because the browser moves it.
- Text contrast of 4.5 to 1, or 3 to 1 when large, also over images and halfway through a passage. The page can be read at 200% zoom.
- Controls are real buttons and links, with a name that says what they do. Images have alternative texts.

## Weight

- Each image has the size of its frame, with `srcset`, and its `width` and `height`, so that nothing jumps. The one of the first screen loads at once and the others when they come near.
- Heavy media loads after the content, with a still image in its place.
- Animate `transform` and `opacity` first. Loops stop out of sight.

## Safe

- No script of third parties that the user did not ask for or that the old site did not have. No key in the page.
- What a visitor types is untrusted: never put it in the page as HTML.
- A form that is not connected says so next to the button, before anyone writes in it, and does not pretend to send. Offer the phone or the address there.

## The ambitious version

When a better effect needs a video, a 3D model or images that do not exist, build the strong version with what there is, in such a way that the asset can take its place later. Then offer the other one: what changes for the visitor, what is missing, and the prompts ready to use, in the same light, materials and framing as the rest, with size, duration, and first and last frame. If you have a tool that can generate it, you may offer that.
