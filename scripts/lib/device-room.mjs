const BALL_M = 1.1;
const POST_M = 1.5;
const LEVEL_M = 6;
const THROWS = new Set(["launcher", "lift", "thermal"]);

// quirk: two numbers are x and z, three are x, y and z.
const spot = (at) => ({ x: at[0], z: at.at(-1), y: at.length > 2 ? at[1] : null });
const isPlace = (at) => Array.isArray(at) && at.length > 1 && at.every(Number.isFinite);

// quirk: from the edge of the box, turned by its yaw, so a long fence is not taken for a wide one.
function gapTo(point, row) {
  const [half, deep] = row.size ? [row.size[0] / 2, row.size.at(-1) / 2] : [POST_M, POST_M];
  const turn = ((row.yaw_deg ?? 0) * Math.PI) / 180;
  const { x, z } = spot(row.at);
  const [dx, dz] = [point.x - x, point.z - z];
  const along = Math.abs(dx * Math.cos(turn) - dz * Math.sin(turn)) - half;
  const across = Math.abs(dx * Math.sin(turn) + dz * Math.cos(turn)) - deep;
  return Math.hypot(Math.max(along, 0), Math.max(across, 0));
}

export function lintDeviceRoom(file) {
  const map = JSON.parse(file.text);
  const devices = (map.contraption_rows ?? []).filter(
    (row) => THROWS.has(row.kind) && isPlace(row.at),
  );
  const stands = (map.stay_rows ?? []).flatMap((row) =>
    (row.stands ?? []).map((part) => ({ ...part, id: row.id })),
  );
  const solids = [
    ...(map.destructible_rows ?? []),
    ...(map.activity_rows ?? []),
    ...(map.rescue_rows ?? []),
    ...stands,
    ...devices,
  ].filter((row) => isPlace(row.at));
  return devices.flatMap((device) => {
    const from = spot(device.at);
    return solids
      .filter((row) => {
        if (row.id === device.id) return false;
        const { y } = spot(row.at);
        if (y !== null && from.y !== null && Math.abs(y - from.y) > LEVEL_M) return false;
        return gapTo(from, row) < (device.radius ?? POST_M) + BALL_M;
      })
      .map((row) => ({
        rule: "L81",
        path: file.path,
        line: Math.max(1, file.text.slice(0, file.text.indexOf(`"${row.id}"`)).split("\n").length),
        message: `${row.id} stands in the ${device.kind} ${device.id}, ${gapTo(from, row).toFixed(1)} m from its middle; a ball needs ${((device.radius ?? POST_M) + BALL_M).toFixed(1)} m`,
        unconditional: true,
      }));
  });
}
