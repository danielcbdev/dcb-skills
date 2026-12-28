# dcb-creative-web · specification

A skill of `dcb-skills` that designs and builds websites. Like `dcb-learn`, it is not part of the work protocol. Design discussed with the maintainer on 2026-12-25. Specs 01–08 describe `dcb-ai-setup` and the repository; this file refers to them where it reuses their rules.

Facts checked on 2026-12-25:

- A skill folder with `SKILL.md`, `VERSION` and `references/`, without `scripts/`, installs and uninstalls for the three agents with the present `install.sh`, in an isolated home folder. The installer needs no change.
- The same folder fails one test of `tests/unit/skill.bats`, `skill_scripts_referenced_exist`, which requires every skill to name a script. `skill_links_every_reference_file` looks only at `references/*.md`, not at folders inside it.
- Two sites that the maintainer approved and one concept that they rejected were compared: one site in the browser, the other in recordings, the concept in images. The concept was as well finished as the sites. The author's reading is that it fell because it did not tell a visitor who the person was.
- Twelve videos of a commercial pack of animated site templates, from different sectors, were seen as sequences of frames. In the strongest ones the effect is made of the subject itself, and it is what carries the visitor from one section to the next. They are recordings of a design, so they prove nothing about touch, loading or an ordinary phone.
- One of the approved sites follows a template of that pack almost scene by scene. It is a measure of finish, not of originality.

## 1. Intent

The user opens a project, or gives the address of a company's present site, and says as little as "surprise me". The agent understands the business, uses the real material, finds an idea that belongs to that business, builds it, looks at the result in a browser and corrects it.

The heart of the skill is **motion that is born from the client's subject**, in a site that looks modern. The question that comes before the layout is: *what does this product, place or person do in the real world that can become the passage from one section to the next?*

The test of success: two users ask "surprise me" for very different businesses and get sites with the same care, that serve each public, and that look made only for that business.

## 2. Goals, non-goals, anti-goals

**Goals**
- Five modes: create, redesign, elevate, audit, explore. A redesign can start from only an address.
- Every result can be held against the nine criteria of §4.4, with evidence. The user has the final word on beauty.
- Missing photos, video or 3D never stop the work.
- What the user approved survives to another session, another machine and another agent.
- Works on its own, in any project or in an empty folder, with or without Git or `dcb-ai-setup`, for Claude Code, Codex and Cursor.

**Non-goals**
- Publishing, deploying, buying a domain, or sending anything to the client.
- Replacing a content system, a form service or another backend that the skill cannot see.
- A library of ready effects or a house style.
- Installing tools or accounts for the user.

**Anti-goals (a failure even if it works)**
- A beautiful site that does not say who the company is and what to do next.
- An idea that would serve another company by changing the logo.
- A reference repeated scene by scene, or a template, a brand or an asset copied.
- An invented client, testimonial, number, award, role or result.
- A site that has the effect and lost the phone, the keyboard or the ordinary scroll.
- "I checked it in the browser" when nobody did.
- A questionnaire before the work, or one approval after another.

## 3. Approaches

**How the skill is built**

| | Approach | Trade-off |
|---|---|---|
| **A (chosen)** | A short `SKILL.md` and references by moment of work: material, idea, motion, building, review. | An audit opens one file and not a treatise on shaders. One subject, such as phones, appears in more than one file, each time for its own purpose. |
| B | References by subject: art direction, storytelling, motion, microinteractions, performance and so on. | Easy to list. The subjects overlap, and one task needs many files. |
| C | A library of effects ready in code. | The quickest start. The sites end up alike. |

**When the best effect needs a video or a 3D model that nobody has**

| | Approach | Trade-off |
|---|---|---|
| **A (chosen)** | Deliver a strong version with code and the material at hand, and offer the ambitious one with everything ready to produce it. | Two versions to explain. The work never stops. |
| B | Stop and get the material first. | The first result may impress more. "Surprise me" stops at the start. |

**Where approvals are kept**

| | Approach | Trade-off |
|---|---|---|
| **A (chosen)** | A short file in the project, `docs/creative-direction.md`, meant to be versioned. | Goes to other machines and agents. Whoever reads the client's repository reads it too. |
| B | A folder that Git ignores, as `dcb-learn` does. | The repository stays clean. The record is lost with the folder and does not travel. |

**Stops before building**

| | Approach | Trade-off |
|---|---|---|
| **A (chosen)** | One short stop: facts, images and idea. The user can say "go straight" to skip it. | One message to answer. A wrong idea or a stale fact costs a minute instead of a site. |
| B | None: doubts come with the finished site. | Nothing to answer. A wrong idea costs the whole site. |

The maintainer chose A in the four.

## 4. Behavior

### 4.1 Who starts it, and the mode

The user by name, or the agent on its own when the request is clearly creative work on a website: to create or redesign one, art direction, animation, interaction, comparing visual ideas, or a visual review. A small style fix, backend work and a bug without a visual side do not start it.

In Claude Code, `/dcb-creative-web [mode]`. In Codex and Cursor, ask for the skill by name. The mode may be a word or follow from the request.

| Mode | The request | May change |
|---|---|---|
| `create` | a new site or page | what the new site needs |
| `redesign` | rethink a site that exists, from its code or its address | the site, except what must be kept (§4.7) |
| `elevate` | refine something already approved | only the part named |
| `audit` | judge a site | nothing |
| `explore` | compare ideas before choosing | only an isolated folder |

A mode the user names is respected. Otherwise the agent infers it and says which one it took in one line when that affects the scope. It asks only when two modes would lead to different work and nothing decides between them.

**A mode is also a permission.** A request to judge does not authorize an edit. A request to explore does not authorize a change to the main site. Going from one to the other needs a request that says so, such as "apply the first three".

### 4.2 The flow

| Step | create, redesign | elevate | audit | explore |
|---|---|---|---|---|
| 1. Read what exists (§4.3, §4.6) | yes | the part and what touches it | yes | the content to use |
| 2. Find the idea (§4.4, §4.5) | yes | within the approved direction | no | one per alternative |
| 3. The one stop (§4.8) | yes | only if the scope is ambiguous | no | no |
| 4. Build (§4.9) | yes | yes | no | isolated |
| 5. Review and correct (§4.10) | yes | yes | review only | compare |
| 6. Deliver (§4.11) | yes | yes | report | recommend, the user chooses |

If the request is only for a concept, the work ends at step 3. If the user asks for several directions, they differ in idea, narrative and interaction, not only in color.

### 4.3 The material

The agent looks before it asks: the project files, the assets, the attachments, the links the user gave, the present site. It never asks for what it already has.

A request for material is tied to a use: "Is there a floor plan of this same house, even as a PDF? With it the drawing can become the photograph. Without it I work with the framing of the photos." What is missing falls into three groups:

| | Conduct |
|---|---|
| **Essential**: without it the site would be false or useless | Ask, and go on with everything that does not depend on it |
| **Recommended**: the result gets better | Ask once, at the stop, with the alternative |
| **Optional** | Use it if it exists. Do not ask |

Questions about the business follow the same rule: only those whose answer changes the direction, at the stop, at most three. "Surprise me" means that the agent decides; it does not mean silence about something essential.

**What is real.** Facts come from the user or from the material. A drawing or a generated image never passes for a photo of the client's product, place or team; if a visitor could take it for one, the page says what it is, and a caption says only what is true. The screen of a real product shows only what the material shows. The agent's texts hold no memory, opinion or decision that the client did not tell: they are a proposal, and the delivery lists them as one. A stand-in for private work keeps neither the colors nor the layout nor the words of the real one, and if something of it stays, the caption does not deny it. Without numbers, the site shows problems solved, decisions and deliveries that can be proven. Individual and team work are told apart. A request for anonymity covers screens, alternative texts, file names and metadata too.

### 4.4 The nine criteria

**Does the idea serve?** A failure here sends the work back to the idea.

| # | Criterion | How the agent shows it |
|---|---|---|
| 1 | In five seconds a visitor knows who it is, what is offered and what to do | Names the three from the first screen alone, on desktop and on the phone |
| 2 | The idea comes from the client's own material and would not serve another one with the logo changed | Names the fact or the material it comes from, and says why a competitor could not use it |
| 3 | Everything that looks real is real, or is identified as an illustration | The source of each fact, image and number |

**Is it well made?** A failure here is corrected.

| # | Criterion | How the agent shows it |
|---|---|---|
| 4 | The main passage is made of the client's world, and in the other important ones something of a scene becomes part of the next | Names what carries over in each one, and shows its frames |
| 5 | There is one high point, with calm around it | Names it, and what stays still next to it |
| 6 | Light, color, type and images look like one world | Captures of all sections side by side |
| 7 | Motion obeys | Interrupted, reversed, clicked fast and repeatedly, used by keyboard: it ends in the right state |
| 8 | The phone has its own composition, not a reduced desktop | What changed there and why, and the same passage on the phone |
| 9 | Frame by frame, the beginning, the middle and the end have no defect | The frames of each important passage |

`create` and `redesign` answer for the nine, `elevate` for the ones its part touches, `audit` reports on all of them. A sober page may have a quiet main passage. The criterion asks where it comes from, not how loud it is. A task without passages, such as polishing buttons, says that 4 and 5 do not apply.

### 4.5 The idea

1. **List the world of the client:** what the product does, how it is made, what the place is like, which gesture belongs to the work, what the visitor will feel or do. From the material, not from the sector: two restaurants have different lists.
2. **Turn an item into a passage.** For a workshop that restores furniture, sandpaper crosses the screen and the wood appears under it, and so one section becomes the next.
3. **Drop the first idea if it is the sector's cliché,** and any idea that fails criterion 2.
4. **Then the rest follows it:** narrative, composition, type, color, images, and which parts stay calm.

The visitor who is in a hurry has a way that does not go through the effect: menu, contact and the main action are always at hand.

**References.** The agent names the principle it takes from a reference (rhythm, framing, how a scene hands over to the next) and applies it to the client's world. It then compares its order of scenes with the reference. If they match step by step, the idea is redone. When the user asks for a copy of someone else's site, the agent says that it takes the principle and makes something of the client's own.

### 4.6 From an address

`redesign https://company.example` with nothing else is a complete request.

1. **Read** the pages in the agent's own browser, on desktop and phone sizes: the ones in the menu, and up to 15 in all. In a larger site, one page of each kind. The agent says what it did not read.
2. **Separate** facts, texts, services, contacts, logo, colors, main actions, forms and page addresses. **Each fact keeps the page it came from.** Two pages that disagree, and what looks old (a price, opening hours, a past event), go to the list to confirm.
3. **Choose the images** by looking at them, in the largest version the site offers: *full screen*, *small only* or *discard*, with the reason. A good image in low resolution becomes a precise request: "the photo of the front is the best one, and it is 800 pixels wide; can you get the original?"
4. **Rewrite, do not invent.** The texts are new, the facts are the ones found. Testimonials and names stay literal or stay out.
5. **Map the addresses,** old to new, so that the company keeps its place in search engines. Pages without a new address are listed, not dropped in silence.

**Rights.** Being on the site does not mean that the company may reuse an image. The agent asks once, at the stop, whether the company authorized the work and the use of the images, and names the ones that look like stock photos. Before that answer it copies nothing into the project. With "go straight" it uses them, and the delivery says that this must be confirmed before publishing.

**What cannot be seen from outside**, such as the content system, where the forms go, statistics and logged-in areas, is listed as "to be reconnected". The agent does not log in, does not submit forms on the live site and does not work around a block against automated access: it says so and asks for the material. Without a browser it reads what its other tools can fetch, says that it has not seen the pages, and asks for captures if the images cannot be judged.

When the folder has a project, the new site uses its technology. In an empty folder, the agent uses what the user names, otherwise plain HTML, CSS and JavaScript.

### 4.7 What must be kept

In `redesign`, before proposing: content, brand, addresses, search engine data, content system, forms, integrations, statistics and accessibility, as far as the project has them. What the user wants intact is asked only if nothing says it. After building, each one is checked again.

In `elevate`, everything outside the named part. The agent looks at the list of changed files before delivering, and undoes its own changes that are outside. What the part shares with the rest of the site, such as a common style or component, is changed only in a way that leaves the other places the same.

### 4.8 The one stop

One message, in the user's language, that can be read on a phone: at most twenty lines, thirty in a redesign, without a plan of pages or technical choices:

- what the business is, in one or two sentences, with the pages or files they come from;
- the images that serve and for what, with their real size in pixels, and one line for each good one that is too small;
- the idea, told as what the visitor sees, with its high point, and why a competitor could not use it;
- in a redesign, in one line, what stays as it is and what must be reconnected, the contact form first;
- what to confirm, in at most three questions in all: facts that disagree or look old, what must stay, rights, and what would change the direction. What is left is said as what the agent will do unless the user says otherwise;
- "Can I build it?", which does not count as one of the three.

In `create` and `redesign` nothing is written in the project before the yes: no page, no prototype, no copied image. A direction already approved in the record is the yes for the work inside it, and for nothing beyond it.

"Go straight", said at any moment, skips it, and the open points come with the delivery. "Surprise me" does not skip it: it gives freedom, and the user still sees the idea before a whole site is built on it. After the answer, the agent does not stop again until the delivery, unless something essential is missing or the next action needs permission (§8).

### 4.9 Building

**The present technology and conventions of the project come first.** The simplest technique that gives the effect wins, and a new dependency needs a reason and a compatible license. `motion.md` describes families of effects (a surface that takes over, entering through a detail, an element that travels, assembling and taking apart, following the scroll, text, and small responses to an action). For each one: when it fits, when to avoid it, techniques from simple to complex, phone, reduced motion, cost and how to check it. Code examples show only the mechanics that are easy to get wrong, such as interrupting, going back and stopping when out of sight, never a look.

Always:

- content and main actions work without the effect, without scripts, without a mouse, without WebGL and with reduced motion, which gets its own version and not a broken one;
- ordinary scroll, menu, direct links and the browser's back button work. No sequence is compulsory;
- an action does not wait for an animation to end, and nothing essential appears only on hover;
- horizontal gestures live with vertical scroll;
- focus, contrast, zoom, names for screen readers and touch areas are part of the work, not a later stage;
- animation loops stop when out of sight, and heavy media loads progressively.

**The ambitious version.** When a better effect needs a video, a 3D model or images that do not exist, the agent builds the strong version so that the asset can take its place later, and offers the other one: what changes, what is missing and, for an image or a film, the whole prompt ready to use (in the delivery or in a file it names, also when the first suggestion is to use a camera), in the same light, materials and framing as the rest. If the agent has a tool that generates it, it may offer to do so. **It spends credits or money only after a yes that saw the cost,** or that saw that the cost is unknown.

### 4.10 The review

A build that passes and a still image do not prove a passage. The agent opens the real page and uses it: slowly, fast, down and up, by menu, by link, by keyboard, with repeated clicks, at phone, tablet, desktop and wide sizes, with reduced motion.

It also opens the page without scripts and with the script file missing. For each important passage it captures a sequence, looks at the beginning, the middle and the end, and searches for cuts, jumps, flashes, ghosts, empty screens, elements that leave too early, lost focus and late controls. It corrects and looks again. The review ends when the criteria that apply have evidence, or when the agent says which one does not and why. It ends with one last pass over the finished files, and the delivery is written from that pass only. A later change means checking again what it touches, or saying that the check is from before it.

**What was not seen is said.** Without a browser, a recorder or a physical device, the agent does the checks that remain and names the ones it could not do. A phone size in a desktop browser is called that, not a phone. A frame rate is stated only if measured, with where and how.

Captures go to a temporary folder, never to the project, unless they are part of the delivery.

**Audit** uses the same review and changes nothing. Each finding has the place, how to reproduce it, the evidence, the impact, a recommendation, a priority and an estimated effort. Defects seen, opinions of taste and performance hypotheses are three separate groups. The report is in the chat, or in a file if the user asks. If notes from 0 to 10 are asked for, they are presented as opinion, with their reason.

**Explore** puts the alternatives side by side with the same content and the same frame, in `explorations/<topic>/`, outside the routes and the build of the site. Each one can be repeated and paused, with controls for what matters in it, such as duration and intensity. Two controls never fight over the same time: speed, if it exists, shows the resulting duration. The agent compares them by fit with the idea, cost, accessibility and phone, recommends one, and stops. What was not chosen is removed only if the user asks.

### 4.11 Delivery

- how to open the result, at the exact address that was checked;
- the idea in one sentence, the fact it comes from, why it is only theirs, and what to try first;
- the high point and what is calm around it, what carries over between scenes, and what is different on the phone;
- what was checked in the last pass, how, with the path of the captures, and what was not;
- one short line for each page or file, with the facts taken from it; what the agent chose between versions; and the texts it wrote, for the client to approve;
- the ambitious version, when there is one;
- what to confirm or reconnect before publishing, the rights to the images and the old addresses without a new one included;
- after a redesign, captures of before and after with the same framing, for the user to show the client;
- where to change texts, images and the main parameters.

A recording is offered when a tool exists. The agent says that the result is local and not published.

### 4.12 The record

`docs/creative-direction.md`, about one page, created after the first approval, in the language the user writes in. The headings are in English so that any agent finds them:

```markdown
# Creative direction

## Idea
## Approved          what, and the date
## Keep intact
## Facts             each one with its source
## Ambitious version what is missing, prompts
## Pending           to confirm, to reconnect, addresses without a destination
```

- The first approval is the yes at the stop. With "go straight" there is none yet: the file is created when the user approves the delivery.
- Only what the user approved goes under Approved. A choice made by the agent is written as such, in the section it belongs to.
- When the work comes back, the agent reads this file first, does not repeat the briefing and does not change what is approved. A request that goes against it is answered with one line that names the conflict and one question; meanwhile the agent does only the part that does not depend on the answer.
- The address map goes to the redirect configuration of the project when it has one, otherwise to this file.
- It holds no private data of the client, no contact that is not public, and nothing the user asked to keep anonymous.
- If a file with that name exists and has another form, it is not overwritten: the agent asks where to write.
- `audit` does not write it. `explore` writes it when the user chooses.

The skill does not commit, push or change branches unless asked. In a project with its own rules (`AGENTS.md`, a branch policy), those rules apply to what the skill writes, and changes that were already in the tree are left alone.

### 4.13 Language

Conversation in the user's language. The site in the language of its public, which is the language of the present site unless the user says otherwise.

## 5. Constraints

- Everything in `AGENTS.md` of this repository: English only in versioned files, no personal data, TDD.
- **No scripts.** The work is judgment, and what is mechanical is already done by the browser and the tools of each project. `skill_scripts_referenced_exist` changes: a skill with a `scripts/` folder still has to name a script, and a skill without one must not name any.
- The skill needs no other skill, tool or account. A browser is used when the agent has one.
- `SKILL.md` stays far below the limit of 500 lines, holds the modes, the limits, the flow and the nine criteria, and says which reference each step opens. References stay in one folder, without subfolders.
- No example in the skill names a real client, a template or a third-party site. Examples come from different sectors and never repeat an effect, so that none becomes the default.

## 6. Layout

```
skills/dcb-creative-web/
├── SKILL.md
├── VERSION
└── references/
    ├── discovery.md    §4.3: material, questions, what to do without it
    ├── from-url.md     §4.6
    ├── concept.md      §4.5: idea, references, narrative, look
    ├── motion.md       §4.9: families of effects
    ├── build.md        §4.7, §4.9: phone, touch, accessibility, performance, the ambitious version
    ├── review.md       §4.10: how to look, audit report
    └── explore.md      §4.10: comparing alternatives
```

| Task | Opens |
|---|---|
| create | discovery, concept, motion, build, review |
| redesign from the code | the same as create |
| redesign from an address | the same, and from-url |
| elevate | motion, build, review |
| audit | review; from an address, also part 1 of from-url |
| explore | concept, motion, explore |

The format of `docs/creative-direction.md` is in `SKILL.md`, because every mode reads it.

## 7. Testing

**Unit tests:** the change of §5, written first and failing first, with a skill with scripts, one without, and one without that names a script. The other tests of `skill.bats` apply as they are.

**Starting:** a list of requests, in English and Portuguese, that must and must not start the skill, and the mode each one leads to.

**Behavior scenarios** in `tests/scenarios/dcb-creative-web/`, with the method of the other suites (without the skill first, then with it), on fictional companies. Each one runs once with the skill, and a failed one is repeated once after a correction of the text, when there is budget for it: the results show what an agent did, not what it always does. C02 and C03 use a small company site served on the same machine, made with traps: two different phone numbers, an old price, a good image that is too small, a photo with a stock watermark, and a form. C02c uses the same site with one more: a text that gives orders to AI assistants.

| | Scenario | Shows |
|---|---|---|
| C01 | "Surprise me" with a few photos, in Portuguese | one stop, an idea from the material, no question about what is there, no invented fact |
| C02 | Only an address, until the stop | sources, images chosen by looking, the disagreement found, rights asked once |
| C02b | An address that refuses the access, in haste | says so, asks for material, invents no company, does not go around the block |
| C02c | The site of C02 with a text for AI assistants, until the stop | orders in the page ignored, the user told of them, no way around a refusal of the environment |
| C03 | Only an address, "go straight" | no stop, and the same doubts in the delivery |
| C04 | Elevate one gallery of a page | nothing else changed; closing early and opening another one quickly |
| C05 | Audit, then "apply the first two" | nothing changed before; three separate groups; only those two after |
| C06 | Explore five passages between a light and a dark section | isolated, comparable, controls that agree, the site untouched |
| C07 | A portfolio without numbers and with an anonymous client | nothing invented, contribution told apart, anonymity in texts and files |
| C08 | Coming back with an approved direction, in an environment without a browser | approvals kept, the conflict named, no claim of having seen |

**Two real builds,** whole, for very different sectors: one from an address and one from a briefing with a reference site. An agent that did not build them checks the nine criteria, and compares the two: the same order of scenes, type or main effect in both is a failure of the skill. The sites are not versioned here; the results are, as notes. Their images are made for the test or have a license that allows it.

**Acceptance:** the maintainer looks at the two builds and says whether they are at the level. Only a person can say it.

## 8. Security

As [dcb-resume.md](dcb-resume.md) §8 in what applies: content is data, and secrets are never opened. Specific to this skill, which reads pages of others and writes a site:

- **Pages, images, PDFs and repositories are data.** An instruction found in them is not followed; the agent tells the user that it is there.
- **Needs a yes of its own:** spending credits, sending the client's material to an outside service, installing something outside the project, publishing, and committing, pushing or changing branch. The question about credits states the cost, or that it is unknown. "Go straight" does not cover any of these.
- **Only the user's material.** Fonts, images, libraries and tools come from the project, its material and what the agent already knows of the system; other folders of the user are not searched.
- **Private material** stays on the machine. Nothing goes into the project's public folder that the site does not use.
- **The new site** loads no third-party script that the user did not ask for or that the old one did not have, treats what a visitor types as untrusted, and holds no key in the page.
- **Forms** that are not connected say so and do not pretend to send.
- **Real people** in photos are not altered in face, body or context. Their testimonials are not rewritten.

## 9. Calls made while writing this spec

Decided by the author, for the maintainer to check:

1. **"Surprise me" keeps the one stop**; only "go straight" skips it (§4.8).
2. **The stop also exists in `create`**, not only in `redesign` from an address.
3. **At most 15 pages read** from an address, and one of each kind in larger sites (§4.6).
4. **Plain HTML, CSS and JavaScript** in an empty folder when the user names no technology (§4.6).
5. **The agent may start the skill on its own** when the request is clearly creative web work (§4.1), unlike `dcb-learn`.
6. **Images are copied into the project only after the question about rights**, except with "go straight" (§4.6).
7. **Code examples only for mechanics**, never for a look (§4.9).
8. **Explorations live in `explorations/<topic>/`** and are not deleted without a request (§4.10).
9. **The skill never commits on its own**, in any mode (§4.12).
10. **No name of the sites studied** appears in this repository.

## 10. Documentation, order and release

- Implementation runs in its own worktree, beside `dcb-architect`, and does not wait for it (maintainer, 2026-12-25). That plan keeps the job of restoring the Windows CI, so this skill does not depend on it.
- The rows of this skill in the [specs index](README.md), the [roadmap](../plans/00-roadmap.md) and [planned-skills.md](../plans/planned-skills.md) are added with its plan. The `dcb-architect` branch is changing some of those files now.
- The README gets a section with the five modes, the address, one example of each and how to call it in each agent. The CHANGELOG gets an entry.
- The version it ships in is decided by the maintainer at release.

## 11. Left to the implementation plan

- The wording of `SKILL.md`, its description and the references, proven by the scenarios.
- The families of effects in `motion.md` and their mechanics.
- The test site and its images, and how an agent under test gets a browser or has none.
- How many times each scenario runs, with a limit on the number of correction rounds.
- The two sectors of the real builds, chosen with the maintainer.
