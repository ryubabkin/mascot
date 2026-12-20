// One queue per owner. The caller supplies the shared ID allocator and routes
// replies. Question and permission cards share a lifetime, never a decision.
export function cardQueue(nextId, send) {
  const pending = new Map();
  const ask = (message, signal) => new Promise((resolve, reject) => {
    if (signal?.aborted) return resolve({allow:false});
    const id = nextId();
    function finish(reply) {
      if (!pending.delete(id)) return false;
      signal?.removeEventListener("abort", cancel);
      resolve(reply);
      return true;
    }
    function cancel() {
      if (finish({allow:false})) send({type:"cancel",id});
    }
    pending.set(id, finish);
    signal?.addEventListener("abort", cancel, {once:true});
    try { send({...message,id}); }
    catch (error) {
      pending.delete(id);
      signal?.removeEventListener("abort", cancel);
      reject(error);
    }
  });
  function withdraw() {
    for (const [id, finish] of [...pending]) {
      if (finish({allow:false})) send({type:"cancel",id});
    }
  }
  return {ask, pending, withdraw};
}
