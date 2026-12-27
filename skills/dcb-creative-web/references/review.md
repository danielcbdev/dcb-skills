# Review

A build that passes and a still image do not prove a passage. Open the real page, use it, correct, and look again.

## In the browser

1. **First screen,** on desktop and at phone size: who it is, what is offered, what to do.
2. **All of it,** down slowly, down fast, and up again. Going up, each passage goes back.
3. **The same position by other ways:** reload twice in the middle of a passage, at phone size too, and open a link to a section. The place and the picture are the same, and never blank.
4. **Another size in the middle of a passage,** and the phone turned and turned back: the visitor is at the same point of the passage, in its right state for the new size.
5. **Hurry:** five fast clicks, close at half way, open another one while the first closes, Back.
6. **Keyboard only:** Tab through all of it. The focus is visible, enters what opens, and comes back when it closes.
7. **Sizes:** 320, 375, 768, 1440 and 1920 pixels wide.
8. **Reduced motion:** all the content, in its own version.
9. **Without scripts, with the script file missing, and with an error on its first line:** all the content is there.
10. **Console and network:** no error, no missing file, every internal link opens.
11. **Forms:** on the local copy only.

Do 3, 5 and 6 also at the exact address that you will give to the user, with its `#section` if it has one. The first opening and closing after a load may behave in another way than the next ones.

## Frame by frame

For each important passage take a sequence, at least ten frames, on desktop and at phone size. Look at the beginning, at the end, and above all at the middle: cuts, jumps, flashes, ghosts, an empty screen, one thing drawn over another, text that cannot be read, an element that leaves too early, a control that comes late.

Put captures of all the sections side by side. They are one world, or one of them is from another site.

## The last pass

Correct and look again, until there is nothing more to change. Then make one last pass over the finished files: every page, the main scenes at the widths of step 7, the frames of the passages, hurry, keyboard, reduced motion and no scripts. Open the images, and write the delivery from this pass only. If it leads to a change, however small, repeat what the change touches: a common style or script touches every page that loads it. The review ends when each criterion that applies has its evidence, or when you say which one has not and why.

In `redesign`, go through the list of what must be kept, made while reading. In `elevate`, compare the rest of the page with the captures from before.

## Without a browser

Do what remains: read the code of each state, check links, files, contrast by calculation and real image sizes. Then name what nobody has seen, such as the motion, the layout and the sizes, and describe it as limit 8 asks. A drawing converted into an image shows the drawing and not the page.

A frame rate is stated only if you measured it, with where and how.

## Audit

The same review, and nothing changes. The report goes in the chat, or in a file if the user asks for one.

Three groups, never mixed:

1. **Defects**, which you saw and can reproduce.
2. **Opinions of taste**, with their reason.
3. **Performance hypotheses**, which you did not measure, with how to measure them.

One numbering runs through the three, from the most to the least urgent in each group, so that "the first two" can only mean numbers 1 and 2. Each defect has the seven parts:

> **3. The menu covers the phone number**
> **Place:** Contact page, header, below 340 pixels of width.
> **Reproduce:** open it at 320 by 640 and scroll 100 pixels.
> **Evidence:** capture `contact-320.jpg`; the last four digits are under the button.
> **Impact:** who wants to call from a small phone cannot read the number.
> **Recommendation:** put the number on its own line below 360 pixels.
> **Priority:** high. **Effort:** small, one rule of CSS.

Then the nine criteria, in one line each: met, not met or not checked. If notes from 0 to 10 are asked for, call them an opinion and give the reason of each one.

When the user asks for some of the findings, that is `elevate`: those findings are the named part, and its steps apply. If one of them needs a wider change, ask before you make it.
