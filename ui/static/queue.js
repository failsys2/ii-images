const $ = (id) => document.getElementById(id);

function newClientId() {
  if (typeof crypto?.randomUUID === "function") {
    try { return crypto.randomUUID(); } catch (_) {}
  }
  return `ii-${Date.now().toString(36)}-${Math.random().toString(36).slice(2, 10)}`;
}

const clientId = (() => {
  let id = localStorage.getItem("ii_client");
  if (!id) {
    id = newClientId();
    localStorage.setItem("ii_client", id);
  }
  return id;
})();

function fmtElapsed(sec) {
  if (sec < 0) sec = 0;
  const m = Math.floor(sec / 60);
  const s = Math.floor(sec % 60);
  return m > 0 ? `${m} мин ${s} сек` : `${s} сек`;
}

function statusRu(st) {
  return {
    queued: "в очереди",
    running: "рендер",
    cooling: "остывает",
    done: "готово",
    cancelled: "отменено",
    error: "ошибка",
  }[st] || st;
}

function thumbImg(j) {
  const url = j.thumb_url || j.input_thumb_url;
  if (!url) return "";
  return `<img class="queue-thumb" src="${url}" alt="" loading="lazy">`;
}

function card(j, { cancel = false, timer = false } = {}) {
  const div = document.createElement("div");
  div.className = "queue-card with-thumb" + (j.status === "running" || j.status === "cooling" ? " running" : "");
  const mine = j.client_id && j.client_id === clientId;
  const elapsed = j.started_at ? fmtElapsed(Date.now() / 1000 - j.started_at) : "";
  const tr = j.translated ? " · переведено" : "";
  div.innerHTML = `
    ${thumbImg(j)}
    <div class="queue-card-body">
      <div>${j.prompt}</div>
      <div class="meta">${j.module} · ${j.profile} · <span class="status-${j.status}">${statusRu(j.status)}</span>
        ${timer && elapsed ? ` · ${elapsed}` : ""}
        ${j.error ? ` · ${j.error}` : ""}
        ${mine ? " · твоя" : ""}${tr}
      </div>
    </div>`;
  if (cancel && mine && ["queued", "running", "cooling"].includes(j.status)) {
    const btn = document.createElement("button");
    btn.className = "btn-cancel";
    btn.style.marginTop = "0.5rem";
    btn.textContent = j.status === "queued" ? "Убрать из очереди" : "Остановить";
    btn.onclick = async () => {
      await fetch(`/api/queue/${j.id}`, { method: "DELETE" });
      refresh();
    };
    div.querySelector(".queue-card-body").appendChild(btn);
  }
  return div;
}

function listItem(j) {
  const li = document.createElement("li");
  li.className = "queue-card queue-row";
  const mine = j.client_id === clientId;
  li.innerHTML = `${thumbImg(j)}<div class="queue-card-body"><div>${j.prompt}</div>
    <div class="meta">#${j.position || "?"} · ${j.module} · ${statusRu(j.status)}${mine ? " · твоя" : ""}</div></div>`;
  if (mine && j.status === "queued") {
    const btn = document.createElement("button");
    btn.className = "btn-cancel";
    btn.textContent = "Убрать";
    btn.onclick = async () => {
      await fetch(`/api/queue/${j.id}`, { method: "DELETE" });
      refresh();
    };
    li.querySelector(".queue-card-body").appendChild(btn);
  }
  return li;
}

async function refresh() {
  const r = await fetch("/api/queue", { cache: "no-store" });
  if (!r.ok) return;
  const q = await r.json();
  $("queue-limit").textContent = `Занято ${q.pending} из ${q.max_size} слотов`;

  const curBox = $("q-current");
  curBox.innerHTML = "";
  if (q.current) {
    curBox.appendChild(card(q.current, { cancel: true, timer: true }));
    curBox.classList.remove("muted");
  } else {
    curBox.textContent = "Ничего не выполняется";
    curBox.classList.add("muted");
  }

  const wait = $("q-waiting");
  wait.innerHTML = "";
  $("q-waiting-empty").classList.toggle("hidden", q.queued.length > 0);
  q.queued.forEach((j) => wait.appendChild(listItem(j)));

  const rec = $("q-recent");
  rec.innerHTML = "";
  q.recent.forEach((j) => rec.appendChild(card(j)));
}

async function pollThermal() {
  try {
    const r = await fetch("/api/thermal");
    const t = await r.json();
    const el = $("thermal");
    if (t.temp_c == null) return;
    el.textContent = `${t.temp_c}°C`;
    el.className = "thermal " + (t.status || "ok");
  } catch (_) {}
}

refresh();
setInterval(refresh, 2000);
setInterval(pollThermal, 8000);
pollThermal();
