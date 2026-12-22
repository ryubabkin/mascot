// Where a conversation's session is in its turn: the only place that changes these, so a flag of one turn never stays
// for the next. createBridge spreads it into the session.
//   busy         a request or an event is with Claude        turn    its number, as the app gave it
//   event        it is about something the app noticed       begun   Claude has started on it
//   stopped      its end is reported as stopped              userStopped  and it was the user who stopped it
//   quick        the quick lane answers it instead
//   spoke, staged, toolUsed, reply, quickUsage, repairUsage  what it has done so far
export function turnState() {
  let over = null, stuck = null;
  return {
    busy: false, turn: undefined, ending: null,
    event: false, stopped: false, userStopped: false, quick: false, begun: false,
    spoke: false, staged: false, toolUsed: false, reply: "", quickUsage: null, repairUsage: null,
    // Taken before anything is sent, so nothing else takes the session meanwhile.
    takes(turn) { this.busy = true; this.turn = turn; },
    opens(event) {
      Object.assign(this, { event, stopped: false, userStopped: false, quick: false, begun: false, spoke: false, staged: false, toolUsed: false, reply: "", quickUsage: null, repairUsage: null });
    },
    stops(byUser = false) { this.stopped = true; if (byUser) this.userStopped = true; },
    quickly() { this.quick = true; this.stopped = true; },
    // Claude's result is in. What the turn was stays readable until settles().
    ends() { clearTimeout(stuck); this.busy = false; },
    settles() { this.quick = false; this.stopped = false; this.event = false; over?.(); },
    // A session closed because its interrupt never came back: whoever waits goes on; its late words stay unsaid.
    letGo() { over?.(); },
    // The turn's end, for whoever waits for it: the same promise for all.
    ended() { return this.ending ??= new Promise(r => { over = () => { over = null; this.ending = null; r(); }; }); },
    // An interrupt may never come back: `then` runs unless the turn ends, or another request starts, first.
    unlessEnded(ms, then) { clearTimeout(stuck); stuck = setTimeout(then, ms); stuck.unref?.(); },
    forgetsStop() { clearTimeout(stuck); },
  };
}
