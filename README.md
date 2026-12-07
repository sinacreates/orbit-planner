# Orbit

**Your week, floating. Finish something and watch it leave the sky.**

A Mac planner for people who make things. Every project is a little planet. Connect them, open one, and take it from first idea to posted.

![The space view](screenshots/space.png)

- **A planet for each project,** shaped and coloured by its category (make your own, with your own pictures)
- **Lines** between projects that belong together
- **Due labels, progress rings and a pulse** so you can see what's pressing
- **Pixel astronaut pets** drifting by

Open a planet and it becomes a workbench: references, script and the film, edit and post checklist side by side.

![Inside a project](screenshots/project.png)

- **References:** paste or drop links, images, files and notes
- **Script:** a plain, quiet writing box
- **History:** finished projects land here, and you can drag them back
- **Trash and Backup:** deleted things can be restored, and everything exports to one file

## Build it

You need macOS 14 or later and Apple's Command Line Tools.

```bash
bash build.sh
```

`Orbit.app` appears in the project folder. Double-click empty space (or press ⌘N) to add your first project.

Want to look around with sample projects first?

```bash
open -n --env ORBIT_DATA=/tmp/orbit-demo Orbit.app --args --demo
```

## Your data

It stays on your Mac, in `~/Library/Application Support/Orbit Planner`. The app only goes online to fetch a preview when you add a link.

The platform names and logos used as categories belong to their owners. Orbit is not connected to any of them.

## Like it? Give it a star ⭐

If you had fun with this or it saved you some time, please consider starring it.

## Usage

© 2026 sinacreates. Free to run for your own personal use. Please don't sell or republish it.
