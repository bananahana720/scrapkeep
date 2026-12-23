const refusedPictures = /pipewire:.*out of buffers/g;

export const STALL_SECONDS = 5;

export function stallWatch(fps) {
  let last, since;
  return (nowSeconds, wholeLog) => {
    const count = wholeLog.match(refusedPictures)?.length ?? 0;
    if (last && nowSeconds > last.now) {
      const stuck = (count - last.count) / (nowSeconds - last.now) >= fps * 0.8;
      since = stuck ? (since ?? last.now) : undefined;
    }
    last = { now: nowSeconds, count };
    return since !== undefined && nowSeconds - since >= STALL_SECONDS;
  };
}

// Has the bot reached its goal, or given up? A run asked to play on to the title still has its ending to show after the win.
export function botFinished(log, game) {
  const goal = game.includes("--self-play-until=title")
    ? "back at the title|ending stalled"
    : "run won";
  return new RegExp(`self-play: (${goal}|run ended|stalled|menus stalled)`).test(log);
}
