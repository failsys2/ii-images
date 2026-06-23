let config = null;
let currentModule = null;
let uploadedName = null;
let myJobIds = new Set();
let wakeLock = null;
let timerInterval = null;
let queueData = null;

const $ = (id) => document.getElementById(id);

function newClientId() {
  // ponytail: randomUUID только в secure context (localhost, https); LAN http — fallback
  if (typeof crypto?.randomUUID === "function") {
    try {
      return crypto.randomUUID();
    } catch (_) {}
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
  return m > 0 ? `${m}:${String(s).padStart(2, "0")}` : `${s} сек`;
}

function statusLabel(st) {
  return {
    queued: "в очереди",
    running: "рендер",
    cooling: "остываем",
    done: "готово",
    cancelled: "отменено",
    error: "ошибка",
  }[st] || st;
}

async function loadConfig() {
  try {
    const r = await fetch("/api/config", { cache: "no-store" });
    if (!r.ok) throw new Error(`HTTP ${r.status}`);
    config = await r.json();
    if (!config.modules || !Object.keys(config.modules).length) {
      throw new Error("пустой список модулей");
    }
    $("load-error").classList.add("hidden");
    $("site-title").textContent = config.site.title || "ii-images";
    $("site-tagline").textContent = config.site.tagline || "";
    renderTabs();
    const first = Object.entries(config.modules).find(([, m]) => m.enabled)?.[0];
    if (first) selectModule(first);
    loadGallery();
  } catch (e) {
    $("load-error").textContent =
      `Не загрузился интерфейс (${e}). Обнови: Ctrl+F5. Адрес в браузере не важен — если так на IP и на 127.0.0.1, скажи в чат.`;
    $("load-error").classList.remove("hidden");
  }
}

function renderTabs() {
  const nav = $("module-tabs");
  nav.innerHTML = "";
  for (const [id, m] of Object.entries(config.modules)) {
    const b = document.createElement("button");
    b.textContent = m.title || id;
    b.dataset.id = id;
    if (!m.enabled) {
      b.classList.add("disabled");
      b.title = "Модуль выключен в конфиге";
      b.disabled = true;
    } else {
      b.title = (m.comfy_alive ? "" : "ComfyUI не запущен · ") + `сделано: ${m.images_done ?? 0}`;
      if (!m.comfy_alive) b.classList.add("offline");
      b.onclick = () => selectModule(id);
    }
    nav.appendChild(b);
  }
}

function selectModule(id) {
  const m = config.modules[id];
  if (!m?.enabled) return;
  currentModule = { ...m, _id: id };
  document.querySelectorAll("#module-tabs button").forEach((b) => {
    b.classList.toggle("active", b.dataset.id === id);
  });
  $("module-stats").textContent = m.comfy_alive
    ? `Обработано этим модулем: ${m.images_done ?? 0} PNG`
    : "ComfyUI не запущен — задачи не примутся";
  const prof = $("profile");
  prof.innerHTML = "";
  (m.profiles_ui || []).forEach((p) => {
    const o = document.createElement("option");
    o.value = p.id;
    o.textContent = p.label || p.id;
    o.dataset.eta = p.eta_min || "";
    prof.appendChild(o);
  });
  prof.onchange = updateEta;
  updateEta();
  $("upload-wrap").classList.toggle("hidden", !m.needs_image);
  uploadedName = null;
  $("preview").classList.add("hidden");
  $("file-label").textContent = "Перетащи фото или нажми";
  const chips = $("examples");
  chips.innerHTML = "";
  (m.example_prompts || []).forEach((t) => {
    const c = document.createElement("button");
    c.type = "button";
    c.textContent = t.slice(0, 42) + (t.length > 42 ? "…" : "");
    c.onclick = () => { $("prompt").value = t; };
    chips.appendChild(c);
  });
}

function updateEta() {
  const o = $("profile").selectedOptions[0];
  $("eta").textContent = o?.dataset.eta ? ` · ожидание ~${o.dataset.eta} мин` : "";
}

async function pollThermal() {
  try {
    const r = await fetch("/api/thermal");
    const t = await r.json();
    const el = $("thermal");
    if (t.temp_c == null) { el.textContent = "—°C"; return; }
    el.textContent = `${t.temp_c}°C`;
    el.className = "thermal " + (t.status || "ok");
    updateGoButton();
  } catch (_) {}
}

function updateGoButton() {
  const hot = $("thermal").classList.contains("hot");
  const full = queueData && queueData.pending >= queueData.max_size;
  const offline = currentModule && !currentModule.comfy_alive;
  $("go").disabled = hot || full || offline || !currentModule?.enabled;
}

async function loadGallery() {
  const r = await fetch("/api/gallery?limit=20");
  const items = await r.json();
  const g = $("gallery");
  g.innerHTML = "";
  items.forEach((it) => {
    const img = document.createElement("img");
    img.src = it.url;
    img.alt = it.name;
    img.title = `${it.module}: ${it.name}`;
    img.onclick = () => showResult(it.url);
    g.appendChild(img);
  });
}

function showResult(url) {
  $("result-hint").classList.add("hidden");
  $("result").classList.remove("hidden");
  $("result-img").src = url;
  $("download").href = url;
  $("result-panel").scrollIntoView({ behavior: "smooth", block: "start" });
}

async function uploadFile(file) {
  const fd = new FormData();
  fd.append("file", file);
  const r = await fetch(`/api/upload?module=${currentModule._id}`, { method: "POST", body: fd });
  if (!r.ok) throw new Error(await r.text());
  const j = await r.json();
  uploadedName = j.name;
  $("file-label").textContent = j.name;
  $("preview").src = URL.createObjectURL(file);
  $("preview").classList.remove("hidden");
}

const drop = $("dropzone");
if (drop) {
  drop.onclick = () => $("file").click();
  $("file").onchange = (e) => { if (e.target.files[0]) uploadFile(e.target.files[0]); };
  drop.ondragover = (e) => { e.preventDefault(); drop.classList.add("drag"); };
  drop.ondragleave = () => drop.classList.remove("drag");
  drop.ondrop = (e) => {
    e.preventDefault();
    drop.classList.remove("drag");
    if (e.dataTransfer.files[0]) uploadFile(e.dataTransfer.files[0]);
  };
}

async function wakeLockOn() {
  if (! $("wake-lock").checked || !("wakeLock" in navigator)) return;
  try {
    if (!wakeLock) wakeLock = await navigator.wakeLock.request("screen");
  } catch (_) {}
}

async function wakeLockOff() {
  if (wakeLock) {
    try { await wakeLock.release(); } catch (_) {}
    wakeLock = null;
  }
}

function updateWakeLock() {
  const busy = queueData?.current || (queueData?.queued?.length > 0);
  if ($("wake-lock").checked && busy) wakeLockOn();
  else wakeLockOff();
}

function renderQueue(q) {
  queueData = q;
  const pending = q.pending || 0;
  $("queue-count").textContent = pending;
  $("queue-empty").classList.toggle("hidden", pending > 0);

  const cur = q.current;
  const curEl = $("queue-current");
  if (cur && ["running", "cooling"].includes(cur.status)) {
    curEl.classList.remove("hidden");
    const temp = cur.status === "cooling" ? ` · ${cur.temp_c || "?"}°C` : "";
    $("queue-current-text").textContent = `${cur.prompt}${temp}`;
    const started = cur.started_at || cur.created;
    const elapsed = Date.now() / 1000 - started;
    $("queue-timer").textContent = fmtElapsed(elapsed);
  } else {
    curEl.classList.add("hidden");
  }

  const list = $("queue-list");
  list.innerHTML = "";
  (q.queued || []).forEach((j, i) => {
    const li = document.createElement("li");
    li.innerHTML = `<span class="queue-pos">#${i + 1}</span><span class="queue-prompt">${j.prompt}</span>`;
    if (j.client_id === clientId) {
      const btn = document.createElement("button");
      btn.className = "btn-cancel";
      btn.textContent = "✕";
      btn.title = "Убрать из очереди";
      btn.onclick = () => cancelJob(j.id);
      li.appendChild(btn);
    }
    list.appendChild(li);
  });

  const myRunning = cur?.client_id === clientId && ["running", "cooling"].includes(cur?.status);
  $("stop").classList.toggle("hidden", !myRunning);

  // результат для своих завершённых
  for (const j of q.recent || []) {
    if (j.client_id === clientId && j.status === "done" && j.result_urls?.length) {
      if (myJobIds.has(j.id)) {
        showResult(j.result_urls[0]);
        $("status").textContent = "Готово!";
        myJobIds.delete(j.id);
        loadGallery();
        loadConfig(); // обновить счётчик
      }
    }
  }

  updateGoButton();
  updateWakeLock();
}

async function pollQueue() {
  try {
    const r = await fetch("/api/queue", { cache: "no-store" });
    renderQueue(await r.json());
  } catch (_) {}
}

async function cancelJob(id) {
  await fetch(`/api/queue/${id}`, { method: "DELETE" });
  myJobIds.delete(id);
  pollQueue();
}

$("stop").onclick = async () => {
  if (queueData?.current?.id) await cancelJob(queueData.current.id);
};

$("go").onclick = async () => {
  const prompt = $("prompt").value.trim();
  if (!prompt || !currentModule) return;
  if (currentModule.needs_image && !uploadedName) {
    $("status").textContent = "Сначала загрузи фото";
    return;
  }
  $("status").textContent = "Добавляем в очередь…";
  try {
    const body = {
      module: currentModule._id,
      profile: $("profile").value,
      prompt,
      image_name: uploadedName,
      client_id: clientId,
    };
    const r = await fetch("/api/job", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(body),
    });
    const text = await r.text();
    if (!r.ok) {
      let msg = text;
      try { msg = JSON.parse(text).detail || text; } catch (_) {}
      $("status").textContent = msg;
      return;
    }
    const j = JSON.parse(text);
    myJobIds.add(j.job_id);
    $("status").textContent = `В очереди (#${j.position}). Результат появится ниже в «Результат».`;
    $("prompt").value = "";
    pollQueue();
    $("result-hint").classList.remove("hidden");
    $("result-hint").textContent = "Генерируем… результат появится здесь автоматически.";
    $("result-panel").scrollIntoView({ behavior: "smooth", block: "nearest" });
  } catch (e) {
    $("status").textContent = String(e);
  }
};

$("wake-lock").onchange = updateWakeLock;
document.addEventListener("visibilitychange", () => {
  if (document.visibilityState === "visible") updateWakeLock();
});

loadConfig();
setInterval(pollThermal, 8000);
setInterval(pollQueue, 2000);
setInterval(() => {
  if (queueData?.current?.started_at) {
    const elapsed = Date.now() / 1000 - queueData.current.started_at;
    $("queue-timer").textContent = fmtElapsed(elapsed);
  }
}, 1000);
pollThermal();
pollQueue();
