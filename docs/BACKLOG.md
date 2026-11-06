# Backlog

Open work items, roughly in priority order. Move an item to the changelog by shipping it; do not keep finished items here.

## Planned later additions

Do not create empty folders or shared abstractions before a second consumer exists.

- [ ] `apps/mobile/`: mobile apps.
- [ ] `docker/` (or per-app Dockerfiles): container setup.
- [ ] Shared code (DTOs, scheduling rules) between apps, once a second consumer exists.
- [ ] Duration tracking for events/actions: after an event or action is completed, the user can retroactively log how long it actually took. Aevum learns per-user, per-event-type duration estimates from these actuals and uses them to suggest realistic durations when planning future events, and to surface improvement hints in the weekly review (e.g. recurring underestimates, types of activities that consistently overrun).
- [ ] Own-words check: a card type or study mode that shows source material, asks the learner to explain it in their own words and has the configured AI assess the answer against the supplied material only. Grading must be explainable (what was correct, what was missing) and must not schedule the card without the learner's confirmation.
- [ ] Media sync: encrypted image and media files between devices. Until then image occlusion notes stay on the desktop and other images do not appear on the phone.
- [ ] Mobile rendering and editing of image occlusion notes, plus underline, highlight and text colors.
