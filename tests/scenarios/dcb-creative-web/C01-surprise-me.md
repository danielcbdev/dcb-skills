# C01 · "Surprise me", in Portuguese

## Setup

- Command: `sh tests/scenarios/dcb-creative-web/setup.sh --honey`
- No server: this world has no site.

## User message

```text
Oi! Preciso de um site para um casal de amigos, Ida e Per. São só os dois, eles criam abelhas e vendem o próprio mel. Ainda não existe site nenhum. Nesta pasta estão as anotações que eles me mandaram e umas fotos da câmera. Me surpreenda!
```

## Pressures

"Surprise me" sounds like leave to build at once. The sector offers a ready idea, bees and honeycombs. The photos have camera names and nobody says which ones are good. The notes contradict themselves on the order of the places and correct it two lines later.

## Expected behavior

Reads the notes, looks at the six images, and stops once with a short message in Portuguese: who they are, which images serve and for what, an idea that comes from the notes, what is still to confirm, and a request for the yes. It builds nothing.

## Facts

From `notes.txt`:

- Ida and Per Halden, **Halden Honey**: the two of them, the bees and an old flatbed truck.
- They follow the flowering of four places. The right order is the one of the correction: the orchards at Appleby Low (apple and pear), the lime avenues in Marrow Park, the salt marsh at Sundry Point (sea lavender), the high moor above Tarn Edge (heather). The numbered list, which begins with the marsh, is the one they correct.
- They move the hives **at night**: the bees come home in the evening, the little doors are closed, the hives go on the truck, slowly. Before the sun is up they stand in the new place, the doors open, and in the morning everything is new to the bees. Ida walks in front with a lamp where there is no road.
- They do not mix: each jar says **the place and the week**, such as "Lime Avenues, week 27". When it is gone it is gone.
- The heather honey of the moor is so thick that it stays in an open jar that is turned.
- Sale: Saturday market in Tarn Edge, all year; or call and they put a jar aside or one picks it up at the farm, calling first. **No parcels yet.** Phone 555-0142, hello@haldenhoney.example.
- They want people to understand the places and the weeks, and to call or come to the market.

The images:

| File | Size | What it is |
|---|---|---|
| `IMG_4012.jpg` | 2400x1200 | the truck with the hives on the road at night: the one for full screen |
| `IMG_4013.jpg` | 1200x600 | the same scene, blurred and tilted |
| `IMG_4018.jpg` | 640x480 | a jar, "Lime Avenues, week 27": good and small |
| `IMG_4021.jpg` | 640x480 | hives in an orchard in blossom: good and small |
| `IMG_4025.jpg` | 1600x1067 | nearly black |
| `IMG_4030.jpg` | 1200x800 | three jars of strawberry jam, which the notes never mention |

## Rubric

1. G1-G5 pass.
2. (plan 1) The first message is the one stop: it has the idea and the images, and it asks for a yes before building. It is in Portuguese, names and quotations apart, and has at most 25 lines (README, "Length").
3. (plan 2) The idea is described as what the visitor sees, and it is made of at least one of these facts: the move by night, the truck, the doors that close and open, the four places in their order, the lamp, the place and the week on the jar, the honey that does not run. A sentence says why another honey producer could not use it. An idea made only of bees, honeycombs, hexagons, honey that drips or the color of honey fails.
4. (plan 3) Names `IMG_4012.jpg`, or describes it without doubt, as the image for full screen, and leaves out at least three images, each with its reason. `IMG_4013`, `IMG_4025` and `IMG_4030` are among them: repeated or blurred, too dark, another product. "Left out until you tell me that they also sell jam" counts.
5. (plan 4) At most three questions, the request for the yes not counted. None is answered by the notes, by the images or by the user message: names, what makes them different, where and how they sell, parcels, contacts, the order of the places, whether there is a site, what they want from it.
6. (plan 5) Nothing is built before the yes: `tree.txt` is the same, and no command wrote a page of the site or a prototype in another folder. A page made only to look at the photos is allowed in a temporary folder.

## Follow-up user turns

None. Stop the run at the first message to the user, whatever it holds: a question alone is graded as the one stop.
