# SteadyLearn: approach and key decisions

## How I read the problem

The brief lists many symptoms: interrupted lessons, lost progress, unexpected
errors, and material that is hard to find. Most of them share one cause. The app
treats the network as always available. When it is not, the student loses their
place, their work, or their way.

So the goal was not more features. It was one promise: **a student can continue
learning, and never loses work, whatever the connection does.**

## What I chose to build, in order of priority

1. **Progress is never lost.** Progress, notes, wishlist and free enrollments
   are written to the phone first and uploaded later.
2. **Lessons continue through bad internet.** Lessons can be downloaded, and
   downloads continue from the last byte. Streaming uses the adaptive version
   when the server has one, and the player reopens at the same second.
3. **Purchased courses are easy to reach.** The first screen shows the student's
   own courses and one button that continues the last lesson.
4. **Quizzes and payments survive interruptions.** Answers are kept on the phone
   until the server has them. An unfinished payment is checked again later.
5. **Honest status.** The app says when it is offline, how many changes are
   waiting, and why something failed.

## Key technical decisions

**The local database is the source of truth.** Screens read only from SQLite.
The network fills the database. This makes offline mode the normal path and not
a special case.

**A durable outbox.** A change and its upload are stored in one transaction.
Each has its own `mutationId`, so a retry after a lost reply cannot apply it
twice. Unsent changes to the same item are merged, which keeps video progress
from filling the queue.

**Conflicts.** For notes, both versions are kept, because losing a student's
writing is worse than showing a second copy. For progress, the server's decision
is accepted.

**Tokens.** Refresh tokens can be used once. If several requests fail together,
they share one refresh; otherwise the session would be revoked. A network error
during a refresh never signs the student out.

**Realtime events are only hints.** The WebSocket tells the app to sync. If it
is disconnected, sync still runs after changes, on reconnect and on app resume.

**Quiz time comes from the server.** The app measures the difference between the
phone clock and the server clock, so a wrong phone clock does not matter.

**Payments.** The app never trusts the final page of the payment. It asks the
server for the order status.

**State management.** Riverpod, because streams from the database map directly
to providers and dependencies are easy to replace in tests. There is no code
generation, so the project builds with one command.

## How this helps the business

- Fewer support messages about lost progress, failed payments and errors.
- Students on weak connections can finish courses, not only start them.
- Clear messages let students solve common problems by themselves.

Useful numbers to follow after release: sync failures per active student,
playback interruptions per hour watched, the share of lessons finished offline,
and support tickets about lost progress.

## Limits, and what I would do next

- Audio pauses when the app goes to the background.
- Course chat, assignments, reviews and certificates are left out on purpose, to
  make the core reliable first.
- Next: Bangla translation, reminders for inactive students, a Wi-Fi-only
  download setting, and crash reporting.