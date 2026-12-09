// The keys of each scene are the ones docs/demo/hero.tape, new-chat.tape and closed.tape press for the README's GIFs, but the two are kept apart on purpose and no test compares them: a tape also types the setup, presses `?` and Escape in the hero, and closed.tape stops at a screenshot without the Enter that resumes a chat, so the ordered key presses are not the same list, and the site records real tmux output where a tape records a GIF with its own timings.

/** One thing done to the dashboard at `at` milliseconds into a recording: keys typed into it, or a line sent to a fake agent. */
export type Step = { readonly at: number } & (
  | { readonly keys: readonly string[] }
  | { readonly raw: string }
  | { readonly ctl: readonly [window: string, command: string] }
)

export interface SceneDef {
  readonly id: string
  readonly steps: readonly Step[]
  /** Milliseconds the recording runs. */
  readonly until: number
}

const down = (at: number, count: number, every = 350): Step[] =>
  Array.from({ length: count }, (_, step) => ({ at: at + step * every, keys: ['Down'] }))

/** A right click at a screen cell, as the terminal sends it: the press and the release, 1-based column and row. */
const rightClick = (at: number, col: number, row: number): Step => ({
  at,
  raw: `\x1b[<2;${col};${row}M\x1b[<2;${col};${row}m`,
})

export const SCENES: readonly SceneDef[] = [
  {
    // the list as it is, an agent that stops to ask, and the cursor going to it
    id: 'hero',
    until: 12_000,
    steps: [
      { at: 1_500, ctl: ['api', "permit 'pnpm test --filter api'"] },
      ...down(3_500, 12),
      { at: 8_500, keys: ['Enter'] },
    ],
  },
  {
    // every key, in a popup over the list, left open so the last frame is the list of keys
    id: 'keys',
    until: 4_500,
    steps: [
      { at: 1_000, keys: ['?'] },
      { at: 2_500, keys: ['Down', 'Down', 'Down'] },
    ],
  },
  {
    // a new agent in the project under the cursor
    id: 'new-chat',
    until: 9_000,
    steps: [...down(1_000, 5), { at: 3_500, keys: ['C-n'] }],
  },
  {
    // a project: its header is its main chat, a lead hangs under it and a worker under the lead; a right click on the header opens the chat's menu, and enter on it opens the main chat beside the list
    id: 'project',
    until: 8_000,
    steps: [
      rightClick(2_000, 8, 9),
      { at: 4_500, keys: ['Escape'] },
      { at: 6_000, keys: ['Enter'] },
    ],
  },
  {
    // closed sessions, and one of them resumed
    id: 'closed',
    until: 9_000,
    steps: [
      { at: 1_000, keys: ['C-y'] },
      { at: 3_000, keys: ['Down'] },
      { at: 5_000, keys: ['Enter'] },
    ],
  },
]
