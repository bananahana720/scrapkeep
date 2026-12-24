import {
  MessageChannel,
  Worker,
  isMainThread,
  receiveMessageOnPort,
  workerData,
} from "node:worker_threads";

const LONGEST_WAIT_MS = 120_000;

export function startSideChecks(group, directory, relative) {
  const { port1, port2 } = new MessageChannel();
  const done = new Int32Array(new SharedArrayBuffer(4));
  const worker = new Worker(new URL(import.meta.url), {
    workerData: { sideChecks: { group, directory, relative, port: port2, done } },
    transferList: [port2],
  });
  worker.unref();
  let result;
  return () => {
    if (!result) {
      Atomics.wait(done, 0, 0, LONGEST_WAIT_MS);
      result = receiveMessageOnPort(port1)?.message ?? {
        error: new Error(
          `sketch-lint: the ${group} thread gave no answer in ${LONGEST_WAIT_MS} ms`,
        ),
      };
      port1.close();
    }
    if (result.error) throw result.error;
    return result.checks;
  };
}

function answer({ group, directory, relative, port, done }) {
  // quirk: sketch-lint.mjs imports this file, so a top-level await here would wait for itself.
  import("./sketch-lint.mjs")
    .then(({ SIDE_CHECKS }) => ({ checks: SIDE_CHECKS[group](directory, relative) }))
    .catch((error) => ({ error }))
    .then((message) => {
      port.postMessage(message);
      Atomics.store(done, 0, 1);
      Atomics.notify(done, 0);
    });
}

if (!isMainThread && workerData?.sideChecks) answer(workerData.sideChecks);
