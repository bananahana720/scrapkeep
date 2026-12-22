// gamescope draws at the film's rate even while the game stands still. Once the recorder hands no
// buffers back, gamescope refuses every one of those pictures. A frozen game refuses almost none.
const refused = /pipewire:.*out of buffers/g;

export const STALL_SECONDS = 5;

// Call it with the clock in seconds and the whole log. True once nothing was recorded for STALL_SECONDS.
export function stallWatch(fps) {
  let last, since;
  return (now, log) => {
    const count = log.match(refused)?.length ?? 0;
    if (last && now > last.now) {
      const stuck = (count - last.count) / (now - last.now) >= fps * 0.8;
      since = stuck ? (since ?? last.now) : undefined;
    }
    last = { now, count };
    return since !== undefined && now - since >= STALL_SECONDS;
  };
}
