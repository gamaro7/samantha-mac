(() => {
  const encode = text => new TextEncoder().encode(text), SALTS = {first: encode('samantha link'), second: encode('samantha unlock')}, X25519 = {name: 'X25519'}, KEY_HEAD = [48, 46, 2, 1, 0, 48, 5, 6, 3, 43, 101, 110, 4, 34, 4, 32]
  const PICTURE = 1, VOICE = 2, ASKING = 30000, AWAY = 55000, KEPT = 200, STUCK = 700, BUSY = ['thinking', 'acting', 'speaking', 'needs']
  const [app, gate, guide] = ['app', 'gate', 'guide'].map(id => document.getElementById(id))
  const url = bytes => Link.base64(new Uint8Array(bytes)).replaceAll('+', '-').replaceAll('/', '_').replaceAll('=', '')
  const html = text => esc(String(text ?? ''))
  const state = {mac: 'your Mac', signals: null, channel: null, passkey: null, picture: null, asking: null, screen: localStorage.getItem('screen') === 'on', isReading: false, hasOlder: false, spoken: null, settings: [], phones: [], place: [], opened: '', typed: {}, changing: null, changes: 0, live: null, mic: null, clock: null, ending: null, key: null, visit: null, reaching: null, look: ['speaking', '', ''], turn: Promise.resolve(), newest: null, newer: null, version: null, isUpdating: false}
  const voice = {context: null, isStuck: false, playhead: 0, round: 0, decoding: Promise.resolve(), playing: new Map(), held: false, isOn: localStorage.getItem('voice') !== 'off'}
  const PANES = {General: 'gear', Characters: 'people', Voice: 'wave', AI: 'spark', Control: 'cursor', Remote: 'phone', Learned: 'bulb', Permissions: 'lockshield', Privacy: 'hand'}
  const MOMENTS = {you: ['person', 'var(--soft)'], overheard: ['ear', 'var(--soft)'], her: ['wave', 'var(--tint)'], did: ['check', 'var(--ok)'], failed: ['warn', 'var(--warn)'], question: ['bubble', 'var(--tint)']}
  const MARKS = {step: MOMENTS.did, failed: MOMENTS.failed}, UNANSWERED = 'No answer', NEAR_TOP = 300, APART = 3600, UNREAD_ALOUD = 1000
  const LONGEST = 4000, LARGEST_FILE = 65536, PAUSED_TYPING = 300, SAMPLE = '0', CHATGPT = 'Continue with ChatGPT'
  const SECONDS_FROM_1970_TO_2001 = 978307200, RESTART = 300000, UPDATES_FROM_HERE = '1.10.0'
  const HEARD_BEFORE_UPDATING = ['hello', 'resumed', 'signedOut', 'problem', 'question', 'update']

  const ua = navigator.userAgent
  const system = /iPhone/.test(ua) ? 'iPhone' : /iPad/.test(ua) || (/Macintosh/.test(ua) && navigator.maxTouchPoints > 1) ? 'iPad' : /Android/.test(ua) ? 'Android' : /Mac/.test(ua) ? 'Mac' : /Windows/.test(ua) ? 'Windows' : /CrOS/.test(ua) ? 'Chromebook' : /Linux/.test(ua) ? 'Linux' : 'another system'
  const browser = navigator.brave ? 'Brave' : /EdgA?\/|EdgiOS/.test(ua) ? 'Edge' : /SamsungBrowser/.test(ua) ? 'Samsung Internet' : /Firefox|FxiOS/.test(ua) ? 'Firefox' : /CriOS|Chrome/.test(ua) ? 'Chrome' : /Safari/.test(ua) ? 'Safari' : 'Browser'
  const browserName = `${browser} on ${system}`

  const button = (id, text, go = true) => `<button class="b${go ? ' go' : ''}" id="${id}">${html(text)}</button>`
  const listen = actions => { for (const [id, act] of Object.entries(actions)) document.getElementById(id).addEventListener('click', act) }
  const card = (look, title, text, {main = '', other = '', hint = '', ...actions} = {}) => {
    gate.hidden = false
    gate.querySelector('canvas').dataset.l = look
    for (const [slot, content] of Object.entries({title: html(title), text: lines(html(text)), main, other, hint})) gate.querySelector(`[data-slot=${slot}]`).innerHTML = content
    listen(actions)
  }
  const show = (...view) => {
    app.innerHTML = ''
    card(...view)
  }

  async function hmac(secret, label, more = new Uint8Array()) {
    const key = await crypto.subtle.importKey('raw', secret, {name: 'HMAC', hash: 'SHA-256'}, false, ['sign'])
    const data = new Uint8Array([...encode(label), ...more])
    return new Uint8Array(await crypto.subtle.sign('HMAC', key, data))
  }

  async function code(secret, passkey) {
    const mac = await hmac(secret, 'code', passkey)
    return String(new DataView(mac.buffer).getUint32(0) % 10000).padStart(4, '0')
  }

  function opening() {
    const challenge = new Uint8Array(32)
    new DataView(challenge.buffer).setBigUint64(0, BigInt(Date.now()))
    challenge.set(Link.random(24), 8)
    return challenge
  }

  async function asking(request) {
    const late = setTimeout(() => {
      document.getElementById('hint').textContent = 'No answer from your passkey. Restart your phone or computer.'
    }, ASKING)
    try { return await request } finally { clearTimeout(late) }
  }

  const secrets = credential => {
    const {first, second} = credential.getClientExtensionResults?.().prf?.results ?? {}
    return first && second ? {link: first, unlock: second} : null
  }

  async function unlocking(secret) {
    const material = await crypto.subtle.importKey('raw', secret, 'HKDF', false, ['deriveBits'])
    const seed = await crypto.subtle.deriveBits({name: 'HKDF', hash: 'SHA-256', salt: new Uint8Array(), info: encode('mac password')}, material, 256)
    return crypto.subtle.importKey('pkcs8', new Uint8Array([...KEY_HEAD, ...new Uint8Array(seed)]), X25519, true, ['deriveBits'])
  }

  const unlockKey = async secret => (await crypto.subtle.exportKey('jwk', await unlocking(secret))).x

  async function openingOf(lock, secret) {
    const once = await crypto.subtle.importKey('jwk', {kty: 'OKP', crv: 'X25519', x: lock}, X25519, false, [])
    return url(await crypto.subtle.deriveBits({...X25519, public: once}, await unlocking(secret), 256))
  }

  async function missing() {
    const needs = []
    if (!window.isSecureContext || !crypto?.subtle) needs.push('a secure page')
    if (!window.RTCPeerConnection) needs.push('direct links (WebRTC)')
    if (!window.PublicKeyCredential) needs.push('passkeys')
    if (!window.CompressionStream) needs.push('compression streams')
    if (!window.AudioContext) needs.push('Web Audio')
    if (!await crypto?.subtle?.generateKey(X25519, false, ['deriveBits']).catch(() => null)) needs.push('X25519 keys')
    const capabilities = await PublicKeyCredential?.getClientCapabilities?.().catch(() => null)
    if (capabilities && capabilities['extension:prf'] === false) needs.push('passkey keys (PRF)')
    return needs
  }

  async function connect(secret) {
    state.signals ??= new Link.Signals()
    const room = await Link.Room.of(new Uint8Array(secret))
    state.signals.add(room)
    for (let i = 0; i < 50 && !state.signals.connected; i++) await Link.pause(100)
    const channel = await Link.dial(state.signals, room)
    state.signals.remove(room)
    if (!channel) return null
    const inTurn = act => { state.turn = state.turn.then(() => [state.channel, state.reaching].includes(channel) && act()).catch(() => {}) }
    channel.onText = text => inTurn(() => hear(JSON.parse(text)))
    channel.onBytes = (kind, bytes) => inTurn(() => {
      if (bytes.length < 4 || !fresh(new DataView(bytes.buffer, bytes.byteOffset).getUint32(0))) return
      if (kind === PICTURE) {
        send({type: 'played', id: 'picture'})
        picture(bytes.subarray(4))
      }
      if (kind === VOICE) play(bytes.subarray(4))
    })
    channel.onClose = () => closed(channel)
    return channel
  }

  function send(message) {
    const visit = state.visit
    if (visit) {
      message.number = ++visit.sent
      visit.outbox.push(message)
      if (visit.outbox.length > KEPT) visit.outbox.shift()
    }
    state.channel?.send(JSON.stringify(message))
  }

  function fresh(number) {
    const visit = state.visit
    if (number === undefined || !visit) return true
    if (number <= visit.seen) return false
    visit.seen = number
    return true
  }

  function closed(channel) {
    if (state.channel !== channel && state.reaching !== channel) return
    state.channel = state.reaching = null
    channel.close()
    dropped()
  }

  async function dropped() {
    const visit = state.visit
    if (!visit) {
      quiet()
      return signIn('The link to your Mac closed.')
    }
    unmic()
    if (state.isUpdating) updating(`${state.mac} is back in about a minute.`)
    else head('thinking', `Reconnecting to ${state.mac}…`)
    state.signals?.wake()
    for (let wait = 500, until = Date.now() + (state.isUpdating ? RESTART : AWAY); Date.now() < until; wait = Math.min(wait * 2, 4000)) {
      const channel = await connect(visit.key)
      if (state.visit !== visit) return channel?.close()
      if (channel) {
        state.reaching = channel
        return channel.send(JSON.stringify({type: 'resume', token: visit.token, last: visit.seen}))
      }
      await Link.pause(wait)
    }
    state.visit = null
    quiet()
    signIn('The link to your Mac closed.')
  }

  function leave() {
    quiet()
    const channels = [state.channel, state.reaching]
    state.channel = state.reaching = state.visit = state.newer = null
    state.isUpdating = false
    channels.forEach(channel => channel?.close())
  }

  const anew = button('new', 'Add a passkey', false)

  function invitation(link) {
    try {
      const secret = Link.unbase64(new URLSearchParams(new URL(link).hash.slice(1)).get('pair') ?? '')
      return secret.length === 32 ? secret : null
    } catch {
      return null
    }
  }

  function join() {
    show('speaking', 'Add a passkey', '', {
      main: '<form class="ask" id="paste"><input id="link" autocomplete="off" aria-label="Link from your Mac" placeholder="Link from your Mac"><button class="b go">Add</button></form>',
      other: button('back', 'Back', false),
      back: () => signIn(),
    })
    document.getElementById('paste').addEventListener('submit', event => {
      event.preventDefault()
      const link = document.getElementById('link').value.trim()
      const secret = invitation(link)
      if (!secret) return document.getElementById('hint').textContent = 'That isn’t a link from your Mac.'
      history.replaceState(null, '', new URL(link).hash)
      pair(secret)
    })
  }

  function unreachable(again, check = `Samantha is open on ${state.mac} with Remote on`) {
    show('problem', 'Can’t reach your Mac', `Check that ${check}. On a strict network, join the Mac’s Wi-Fi or use mobile data.`, {main: button('again', 'Try again'), other: anew, again, new: join})
  }

  const verified = (challenge, passkey) => asking(navigator.credentials.get({publicKey: {
    challenge, rpId: location.hostname, allowCredentials: passkey ? [{type: 'public-key', id: passkey}] : [], userVerification: 'required', extensions: {prf: {eval: SALTS}},
  }}))
  const signed = got => ({passkey: url(got.rawId), clientData: url(got.response.clientDataJSON), authenticatorData: url(got.response.authenticatorData), signature: url(got.response.signature)})

  function pair(secret, why = 'Make a passkey here, then confirm on your Mac.') {
    show('speaking', 'Add a passkey', why, {main: button('make', 'Make a passkey'), make: async () => {
      document.getElementById('make').disabled = true
      try {
        const named = `Samantha, ${browserName}, ${new Date().toLocaleString([], {dateStyle: 'medium', timeStyle: 'short'})}`
        const made = await asking(navigator.credentials.create({publicKey: {
          challenge: await hmac(secret, 'pair'),
          rp: {id: location.hostname, name: 'Samantha'},
          user: {id: Link.random(16), name: named, displayName: named},
          pubKeyCredParams: [{type: 'public-key', alg: -7}],
          authenticatorSelection: {residentKey: 'required', userVerification: 'required'},
          attestation: 'none',
          extensions: {prf: {eval: SALTS}},
        }}))
        const keys = secrets(made) ?? secrets(await verified(Link.random(32), made.rawId))
        if (!keys) return show('problem', 'Can’t add it', 'This browser made the passkey but not the key Samantha needs. Try Safari or Chrome.')
        await offer(secret, made, keys)
      } catch {
        pair(secret, 'That didn’t work. Try again.')
      }
    }})
  }

  async function offer(secret, made, keys) {
    show('thinking', 'Connecting…', `Finding ${state.mac}.`)
    state.key = null
    state.newest = newest()
    state.channel = await connect(secret)
    if (!state.channel) return unreachable(() => offer(secret, made, keys), 'the code still shows there. It works once, for 2 minutes')
    state.passkey = made.rawId
    state.code = await code(secret, new Uint8Array(made.rawId))
    send({type: 'pair', name: browserName, clientData: url(made.response.clientDataJSON), attestation: url(made.response.attestationObject), link: url(keys.link), unlockKey: await unlockKey(keys.unlock)})
  }

  function signIn(why = '') {
    show('speaking', 'Sign in', why || `Your passkey checks it’s you by face, fingerprint or screen lock, then connects to ${state.mac}.`, {main: button('go', 'Continue'), other: anew, hint: `${ic('lock')}Direct and encrypted`, new: join, go: async () => {
      document.getElementById('go').disabled = true
      state.newest = newest()
      try {
        const got = await verified(opening(), state.passkey)
        const keys = secrets(got)
        if (!keys) return show('problem', 'Can’t sign in', 'Samantha needs a key from your passkey, and this browser didn’t give one. Try Safari or Chrome.')
        state.passkey = got.rawId
        show('thinking', 'Connecting…', `Finding ${state.mac}.`)
        state.channel = await connect(keys.link)
        if (!state.channel) {
          state.passkey = null
          return unreachable(() => signIn())
        }
        state.key = keys.link
        send({type: 'open', name: browserName, ...signed(got), unlockKey: await unlockKey(keys.unlock)})
      } catch {
        state.passkey = null
        signIn('That didn’t work. Try again, or add a passkey.')
      }
    }})
  }

  async function newest() {
    if (!REPOSITORY) return null
    try {
      const release = await (await fetch(`https://api.github.com/repos/${REPOSITORY}/releases/latest`, {signal: AbortSignal.timeout(5000)})).json()
      return release.tag_name.replace(/^v/, '')
    } catch { return null }
  }

  const isOlder = (version, than) => version.localeCompare(than, 'en', {numeric: true}) < 0

  async function greet({name, version = '0'}) {
    state.mac = name || state.mac
    if (state.visit) {
      if (version === state.version) return
      leave()
      return signIn(`${state.mac} has Samantha ${version} now.`)
    }
    state.version = version
    const wanted = await state.newest
    state.newer = wanted && isOlder(version, wanted) ? wanted : null
    if (!state.newer || state.key && !isOlder(version, UPDATES_FROM_HERE)) return
    const text = `${state.mac} has Samantha ${state.version}. Update it there to ${state.newer}.`
    leave()
    show('needs', 'Update Samantha', text)
  }

  const updating = text => card('thinking', 'Updating Samantha', text)

  function askUpdate(message) {
    card('needs', 'Update Samantha', `From ${state.version} to ${state.newer}\n${message.detail ?? ''}`.trim(), {main: button('update', 'Update'), hint: 'Your passkey checks it’s you first', update: async event => {
      const pressed = event.currentTarget
      pressed.disabled = true
      const signed = await proof(message)
      if (!signed) return pressed.disabled = false
      updating('')
      send(signed)
    }})
  }

  function followUpdate({on, text}) {
    state.isUpdating = on
    if (on) return updating(text)
    if (state.newer) return card('problem', 'Not updated', text, {main: button('again', 'Try again'), again: () => send({type: 'update'})})
    gate.hidden = true
    say('aside', text)
  }

  const isHidden = type => state.visit && (state.newer ? !HEARD_BEFORE_UPDATING.includes(type) : state.isUpdating && type === 'locked')

  function hear(message) {
    if (!fresh(message.number) || isHidden(message.type)) return
    switch (message.type) {
      case 'hello': return greet(message)
      case 'update': return followUpdate(message)
      case 'offered': return show('needs', 'Confirm on your Mac', `Click Add on ${state.mac} if it shows this number.`, {main: `<span class="big">${html(state.code)}</span>`})
      case 'paired':
        leave()
        history.replaceState(null, '', location.pathname)
        return signIn('Added. Your passkey checks it’s you each time you open this page.')
      case 'declined':
        leave()
        return show('problem', 'Not added', `The passkey was declined on ${state.mac}.`, {main: button('new', 'Add a passkey'), new: join})
      case 'signedIn':
        state.visit = {key: state.key, token: message.token, seen: 0, sent: 0, outbox: []}
        state.key = null
        return state.newer ? send({type: 'update'}) : talk()
      case 'resumed': {
        const visit = state.visit, channel = state.reaching
        if (!visit || !channel) return
        state.reaching = null
        state.channel = channel
        visit.token = message.token
        visit.outbox = visit.outbox.filter(sent => sent.number > (message.last ?? 0))
        for (const sent of visit.outbox) channel.send(JSON.stringify(sent))
        return head(...state.look)
      }
      case 'signedOut':
        if (state.isUpdating && state.channel) return
        leave()
        return signIn(message.text)
      case 'problem':
        leave()
        return show('problem', 'That didn’t work', message.text, {main: button('again', 'Try again'), other: anew, again: () => location.reload(), new: join})
      case 'state':
        state.look = [message.name ?? 'speaking', message.text ?? '', message.detail ?? '']
        ready(message.on !== false)
        return head(...state.look)
      case 'said': return say(message.name ?? 'her', message.text ?? '', message)
      case 'past': return past(message)
      case 'cleared': return cleared()
      case 'question': return state.newer ? askUpdate(message) : question(message)
      case 'answered': return message.id === state.card && over()
      case 'settings': return changed(message)
      case 'devices': state.phones = message.devices ?? []; return settings()
      case 'locked': return locked(message)
      case 'hold': return hold(message.on === true)
      case 'silence': return hush()
    }
  }

  function focus() {
    if (matchMedia('(hover: hover) and (pointer: fine)').matches) document.getElementById('words')?.focus()
  }

  function talk() {
    gate.hidden = true
    Object.assign(state, {place: [], opened: '', typed: {}, changing: null, settings: []})
    app.innerHTML = `<div class="ptop"><button class="b" id="gear">Settings</button><b>${html(state.mac)}</b><button class="b" id="out">Sign Out</button></div>
      <div class="scene"><div class="pill"><div class="top"><canvas data-l="speaking" aria-hidden="true"></canvas><div class="txt" id="said">I’m here.</div></div></div>
      <div class="view" id="view"><button class="b" id="show">Show the screen</button></div></div>
      <div class="talk"><div class="thread"><div class="chat" id="chat"></div><button class="b" id="latest" hidden>New messages</button></div><div id="asked"></div>
      <div class="tools"><button class="b" id="voice" aria-pressed="${voice.isOn}">Voice</button><button class="b" id="screen" aria-pressed="${state.screen}">Screen</button><button class="b" id="stop" disabled>Stop</button></div>
      <form class="ask" id="ask"><input id="words" autocomplete="off" enterkeyhint="send" aria-label="Ask" placeholder="Ask"><div class="rec" id="rec" hidden><span><i>●</i> Recording</span><span id="clock">0:00</span></div><button type="button" class="micb" id="mic" aria-label="Talk" aria-pressed="false"${navigator.mediaDevices ? '' : ' hidden'}>${ic('mic')}</button><button class="b go" id="sendit" hidden>Send</button></form></div>
      <div class="layer" id="layer" hidden></div>`
    listen({
      gear: () => enter(''),
      out: () => send({type: 'signOut'}),
      mic: () => talking(!state.mic),
      voice: event => {
        voice.isOn = !voice.isOn
        localStorage.setItem('voice', voice.isOn ? 'on' : 'off')
        event.currentTarget.setAttribute('aria-pressed', voice.isOn)
        if (!voice.isOn) skipSound()
      },
      screen: event => {
        state.screen = !state.screen
        localStorage.setItem('screen', state.screen ? 'on' : 'off')
        event.currentTarget.setAttribute('aria-pressed', state.screen)
        if (!state.screen) hide()
        makeRoom()
        send({type: 'screen', on: state.screen})
      },
      stop: () => send({type: 'stop'}),
      show: () => document.getElementById('screen').click(),
      latest: () => toEnd(document.getElementById('chat')),
    })
    makeRoom()
    const words = document.getElementById('words'), chat = document.getElementById('chat'), layer = document.getElementById('layer')
    for (const [event, act] of Object.entries({click: tapped, change: chose, input: typing, keydown: entered})) layer.addEventListener(event, act)
    let height = 0
    Object.assign(state, {card: null, spoken: null, isReading: false, hasOlder: false})
    chat.addEventListener('scroll', () => {
      if (!chat.isConnected) return
      if (chat.clientHeight === height) state.isReading = !isAtEnd(chat)
      if (!state.isReading) document.getElementById('latest').hidden = true
      askForOlder()
    })
    new ResizeObserver(() => {
      height = chat.clientHeight
      if (!state.isReading) toEnd(chat)
    }).observe(chat)
    if (state.screen) send({type: 'screen', on: true})
    focus()
    words.addEventListener('input', () => {
      document.getElementById('sendit').hidden = !words.value.trim()
      document.getElementById('mic').hidden = !!words.value.trim() || !navigator.mediaDevices
    })
    document.getElementById('ask').addEventListener('submit', event => {
      event.preventDefault()
      const text = words.value.trim()
      if (!text) return
      words.value = ''
      words.dispatchEvent(new Event('input'))
      say('you', text)
      send({type: 'ask', text})
    })
  }

  const here = () => state.place.at(-1)
  const isPage = name => name?.includes('/') === true
  const idOf = row => [row.pane, row.page, row.key ?? row.label].filter(part => part !== undefined).join('/')
  const shown = () => state.settings.filter(row => (row.page ? `${row.pane}/${row.page}` : row.pane) === here()?.name)

  function enter(name) {
    state.place.push({name, title: name || 'Settings', isKnown: !isPage(name)})
    if (isPage(name)) here().title = ''
    arrive()
  }

  function back() {
    state.place.pop()
    arrive()
  }

  function arrive() {
    clearTimeout(state.live)
    Object.assign(state, {typed: {}, changing: null})
    const layer = document.getElementById('layer'), name = isPage(here()?.name) ? here().name : ''
    layer.replaceChildren()
    layer.scrollTop = 0
    if (name || state.opened) look(name)
    settings()
    if (!here()) focus()
  }

  function look(name, fields = {}) {
    state.opened = name
    send({type: 'page', name, fields})
  }

  function changed(message) {
    state.settings = message.settings ?? []
    const asked = state.changing, place = here(), isAnswer = asked !== null && message.id === asked.id
    if (isAnswer) {
      state.changing = null
      if (state.visit) state.visit.outbox = state.visit.outbox.filter(sent => sent.number > asked.number)
    }
    if (isAnswer && message.yes && asked.next !== undefined) {
      state.place.length = 2
      if (asked.next) enter(`${here().name}/${asked.next}`)
      else arrive()
    } else if (place && isPage(place.name) && message.name === place.name) {
      if (message.detail === undefined) back()
      else Object.assign(place, {title: message.detail, isKnown: true})
    }
    settings()
    if (message.text) alert(message.text)
  }

  function change(row, wanted, {next, fields} = {}) {
    const id = String(++state.changes)
    state.changing = {id, row: idOf(row), wanted, next}
    send({type: 'setting', id, name: idOf(row), text: wanted, ...fields && {fields}})
    state.changing.number = state.visit?.sent
    settings()
  }

  function settings() {
    const layer = document.getElementById('layer'), place = here()
    if (!layer) return
    layer.hidden = !place
    if (!place) return
    const from = state.place.at(-2), list = Object.entries(PANES).map(([name, icon]) => `<button data-pane="${name}">${ic(icon)}<span>${name}</span><span class="chev">›</span></button>`)
    const made = document.createElement('div')
    made.innerHTML = `<div class="ptop"><button class="lnk" id="back">${from ? `‹ ${html(from.title)}` : 'Done'}</button><b>${html(place.title)}</b><span class="lnk"></span></div>`
      + (!place.name ? `<div class="group list">${list.join('')}</div>` : place.name === 'Remote' ? remote() + rows() : rows())
    if (layer.firstElementChild) become(layer.firstElementChild, made)
    else layer.append(made)
    fill(layer)
  }

  function become(old, now) {
    if (old.nodeName !== now.nodeName) return old.replaceWith(now)
    if (old.nodeType === Node.TEXT_NODE) {
      if (old.data !== now.data) old.data = now.data
      return
    }
    for (const {name} of [...old.attributes]) if (!now.hasAttribute(name)) old.removeAttribute(name)
    for (const {name, value} of now.attributes) if (old.getAttribute(name) !== value) old.setAttribute(name, value)
    const before = [...old.childNodes], after = [...now.childNodes]
    after.forEach((child, index) => before[index] ? become(before[index], child) : old.append(child))
    before.slice(after.length).forEach(child => child.remove())
  }

  function fill(layer) {
    const all = shown()
    for (const control of layer.querySelectorAll('[data-field], select[data-id]')) {
      const row = all.find(row => control.dataset.field ? row.label === control.dataset.field : idOf(row) === control.dataset.id)
      if (!row) continue
      const wanted = control.dataset.field ? typedIn(row) : state.changing?.row === idOf(row) ? state.changing.wanted : row.value
      if (control.value !== wanted && (control.tagName === 'SELECT' || control !== document.activeElement)) control.value = wanted
    }
    allow(layer)
  }

  function allow(layer) {
    const all = shown(), isEmpty = label => all.some(row => row.label === label && ['field', 'secret'].includes(row.kind) && !typedIn(row).trim())
    for (const control of layer.querySelectorAll('[data-press]')) {
      const {row, button} = pressed(control)
      control.disabled = state.changing?.row === idOf(row) && state.changing.wanted === button.label || button.isMain === true && (button.fields ?? []).some(isEmpty)
    }
  }

  function typedIn(row) {
    const typed = state.typed[row.label]
    return typed === undefined || row.options && !row.options.includes(typed) ? row.value : typed
  }

  function pressed(control) {
    const row = shown().find(row => idOf(row) === control.dataset.row)
    return {row, button: row.buttons.find(button => button.label === control.dataset.press)}
  }

  function tapped(event) {
    const control = event.target.closest('#back, #remote-off, [data-pane], [data-forget], [data-press], button[data-id]')
    if (!control || control.disabled) return
    const {pane, forget, loss, press, id} = control.dataset
    if (control.id === 'back') return back()
    if (pane) return enter(pane)
    if (control.id === 'remote-off') return confirm(`Turn off Remote? This visit ends, and ${state.mac} can’t be reached any more.`) && send({type: 'remoteOff'})
    if (forget) return confirm(`Forget this passkey?\n${loss}`) && send({type: 'forget', id: forget})
    if (press === undefined) return change(shown().find(row => idOf(row) === id), control.getAttribute('aria-checked') === 'true' ? 'Off' : 'On')
    const {row, button} = pressed(control)
    if (button.page === '') return back()
    if (button.page) return enter(`${row.pane}/${button.page}`)
    if (button.file) return download(button.file, row.value)
    if (button.picksFile) return pick(row, button)
    const fields = button.fields && Object.fromEntries(shown().filter(row => button.fields.includes(row.label)).map(row => [row.label, typedIn(row)]))
    change(row, button.label, {next: button.next, fields})
  }

  function chose({target}) {
    if (target.dataset.id) change(shown().find(row => idOf(row) === target.dataset.id), target.value)
  }

  function typing({target, currentTarget}) {
    const label = target.dataset.field
    if (!label) return
    state.typed[label] = target.value
    allow(currentTarget)
    const live = shown().filter(row => row.isLive)
    if (!live.some(row => row.label === label)) return
    clearTimeout(state.live)
    state.live = setTimeout(() => look(here().name, Object.fromEntries(live.map(row => [row.label, typedIn(row)]))), target.tagName === 'SELECT' ? 0 : PAUSED_TYPING)
  }

  function entered(event) {
    if (event.key === 'Enter' && event.target.matches('input[data-field]')) event.currentTarget.querySelector('.go[data-press]:not(:disabled)')?.click()
  }

  function pick(row, button) {
    const input = Object.assign(document.createElement('input'), {type: 'file', accept: '.json,application/json'})
    input.addEventListener('change', async () => {
      const file = input.files[0]
      if (!file) return
      if (file.size > LARGEST_FILE) return alert('This isn’t a character’s file.')
      change(row, button.label, {fields: {File: await file.text()}})
    })
    input.click()
  }

  function download(name, text) {
    const link = Object.assign(document.createElement('a'), {href: URL.createObjectURL(new Blob([text], {type: 'application/json'})), download: name})
    link.click()
    setTimeout(() => URL.revokeObjectURL(link.href), 60000)
  }

  function rows() {
    const all = shown()
    if (!all.length || !here().isKnown) return note(`Waiting for ${html(state.mac)}.`)
    let out = '', card = []
    const close = () => {
      if (card.length) out += g(...card)
      card = []
    }
    for (const row of all) {
      const isLoose = ['note', 'search'].includes(row.kind) || row.section === '' && !row.label
      if (isLoose || row.section !== undefined) close()
      if (row.section) out += sh(html(row.section))
      if (isLoose) out += loose(row)
      else card.push(line(row))
    }
    close()
    return out
  }

  const about = row => row.note ? `<small${row.isProblem ? ' class="bad"' : ''}>${lines(html(row.note))}</small>` : ''
  const box = (row, type) => `<input class="inp" type="${type}" data-field="${html(row.label)}" aria-label="${html(row.label)}" placeholder="${html(row.hint)}" maxlength="${LONGEST}" autocomplete="off" autocapitalize="off" spellcheck="false">`

  function loose(row) {
    if (row.kind === 'note' && row.tags) return `<div class="labels">${tags(...row.tags.map(html))}<span>${html(row.label)}</span></div>`
    if (row.kind === 'note') return row.isProblem ? `<p class="sub bad">${lines(html(row.label))}</p>` : note(html(row.label))
    if (row.kind === 'search') return box(row, 'search')
    const buttons = (row.buttons ?? []).map(button => press(row, button)).join('')
    return row.note ? `<div class="lr"><span class="sub">${html(row.note)}</span>${buttons}</div>` : `<div class="acts">${buttons}</div>`
  }

  function line(row) {
    const label = html(row.label), at = `data-id="${html(idOf(row))}" aria-label="${label}"${row.isDisabled ? ' disabled' : ''}`, number = row.symbol && !MOMENTS[row.symbol] ? `<b class="nth">${html(row.symbol)}</b>` : ''
    const words = `<span>${row.colour ? `<i class="dot" style="background:${html(row.colour)}"></i>` : ''}${row.isProblem && !row.note ? `<span class="bad">${label}</span>` : label}${about(row)}</span>`
    const buttons = (row.buttons ?? []).map(button => press(row, button)), isBusy = state.changing?.row === idOf(row) ? ' aria-busy="true"' : '', place = row.isUnder ? ' class="under"' : number ? ' class="nths"' : ''
    if (row.kind === 'toggle') return `<div>${words}<button class="sw" role="switch" aria-checked="${row.value === 'On'}" ${at}${isBusy}></button></div>`
    if (row.kind === 'choice') {
      const options = (row.options ?? []).map(option => `<option>${html(option)}</option>`).join('')
      const list = `<select ${row.page ? `data-field="${label}" aria-label="${label}"${row.options?.length ? '' : ' disabled'}` : at}${isBusy}>${options}</select>`
      return `<div${place}>${words}${buttons.length ? two(list, ...buttons) : list}</div>`
    }
    if (row.kind === 'text') return `<div>${words}${box(row, 'text')}</div>`
    if (row.kind === 'paragraph') return `<div class="para"><span>${label}</span><textarea class="inp" data-field="${label}" aria-label="${label}" maxlength="${LONGEST}" rows="6"></textarea></div>`
    if (row.kind === 'field' || row.kind === 'secret') return `<div class="para">${number ? `<div class="nths">${number}${words}</div>` : words}${box(row, row.kind === 'secret' ? 'password' : 'text')}</div>`
    if (row.kind === 'moment') {
      const [icon, colour] = MOMENTS[row.symbol] ?? []
      return `<div class="moment">${icon ? `<i style="color:${colour}">${ic(icon)}</i>` : ''}<span><small>${html(row.value)}</small>${label}${about(row)}</span>${buttons.join('')}</div>`
    }
    const [first, second] = row.buttons ?? []
    if (first && !second && first.label === row.label) return whole(row, words)
    if (first?.label === CHATGPT) return `<div class="para">${words}${buttons[0]}</div>`
    if (!row.label && first) return `<div>${first.label === 'Reset…' ? '<span></span>' : ''}${buttons.join('')}</div>`
    const value = ['Allowed', 'Ready'].includes(row.value) ? ok(row.value) : row.value === '✓' ? '<span class="lnk" role="img" aria-label="In use">✓</span>' : row.value ? val(html(row.value)) : ''
    return `<div${place}>${number}${words}${value && buttons.length ? two(value, ...buttons) : value || (buttons.length > 1 ? two(...buttons) : buttons.join(''))}</div>`
  }

  const web = button => `href="${html(button.link)}" target="_blank" rel="noopener"`
  const pressing = (row, button) => `data-row="${html(idOf(row))}" data-press="${html(button.label)}"${state.changing?.row === idOf(row) && state.changing.wanted === button.label ? ' aria-busy="true"' : ''}`

  function whole(row, words) {
    const [button] = row.buttons, end = '<span class="chev">›</span>'
    if (button.link) return `<a ${web(button)}>${words}${end}</a>`
    const labels = row.tags ? tags(...row.tags.map(html)) : '', place = row.isUnder ? ' class="under"' : ''
    if (labels && !button.page) return `<button ${pressing(row, button)}${row.value ? ' aria-current="true"' : ''}><b class="ck">${html(row.value)}</b>${words}${labels}</button>`
    return `<button${place} ${pressing(row, button)}>${words}${labels ? `<span class="val picked"><span>${html(row.value)}${labels}</span></span>` : ''}${end}</button>`
  }

  function press(row, button) {
    const name = html(button.label), about = row.label ? ` aria-label="${button.label === '⋯' ? 'More for' : name} ${html(row.label)}"` : ''
    if (button.link) return `<a class="${row.label ? 'b' : 'lnk'}" ${web(button)}${about}>${name}</a>`
    const look = button.isMain ? ' go' : button.label === CHATGPT ? ' black' : ''
    return `<button class="b${look}" ${pressing(row, button)}${about}>${name}</button>`
  }

  const dateOf = seconds => new Date((seconds + SECONDS_FROM_1970_TO_2001) * 1000)

  function dayName(date, look) {
    const midnight = each => new Date(each.toDateString()), days = Math.round((midnight(new Date()) - midnight(date)) / 864e5)
    return days === 0 ? 'Today' : days === 1 ? 'Yesterday' : date.toLocaleDateString([], look)
  }

  const shape = name => /iPad$/.test(name) ? 'tablet' : /(Mac|Windows|Linux|Chromebook)$/.test(name) ? 'laptop' : 'phone'

  function remote() {
    const browsers = phone => [phone, ...phone.earlier ?? []].map(browser => used(shape(browser.name), html(browser.name), browser.here ? 'Connected now' : dayName(dateOf(browser.lastUsed))))
    const phones = state.phones.map(phone => r(browsers(phone).join(''), html(phone.reach ?? ''), `<button class="b" data-forget="${html(phone.id)}" data-loss="${html(phone.ifForgotten)}">Forget…</button>`))
    return g(r('Remote', 'Turning it off ends this visit', '<button class="sw" role="switch" aria-checked="true" aria-label="Remote" id="remote-off"></button>'))
      + sh('Passkeys') + g(...phones, r('Add a passkey', 'Only at the Mac', ''))
  }

  async function talking(on) {
    const clock = document.getElementById('clock')
    if (on) {
      if (!state.channel) return
      finishTalking()
      soundFor('play-and-record')
      try {
        state.mic = await navigator.mediaDevices.getUserMedia({audio: {echoCancellation: true, noiseSuppression: true, autoGainControl: true}})
      } catch {
        soundFor('playback')
        return say('aside', 'This page isn’t allowed to use the microphone.')
      }
      await state.channel?.speak(state.mic.getAudioTracks()[0])
      send({type: 'talk', on: true})
      const started = Date.now()
      state.clock = setInterval(() => {
        const seconds = Math.floor((Date.now() - started) / 1000)
        if (clock) clock.textContent = `${Math.floor(seconds / 60)}:${String(seconds % 60).padStart(2, '0')}`
      }, 250)
    } else {
      clearInterval(state.clock)
      state.ending = {tracks: state.mic?.getTracks() ?? [], timer: setTimeout(finishTalking, 300)}
      state.mic = null
    }
    showMic(on)
  }

  function showMic(on) {
    const mic = document.getElementById('mic'), rec = document.getElementById('rec'), clock = document.getElementById('clock')
    mic?.classList.toggle('on', on)
    mic?.setAttribute('aria-pressed', String(on))
    if (rec) rec.hidden = !on
    if (clock && !on) clock.textContent = '0:00'
  }

  function finishTalking() {
    const ending = state.ending
    if (!ending) return
    clearTimeout(ending.timer)
    state.ending = null
    send({type: 'talk', on: false})
    silence(ending.tracks)
  }

  function unmic() {
    clearTimeout(state.ending?.timer)
    clearInterval(state.clock)
    silence([...state.ending?.tracks ?? [], ...state.mic?.getTracks() ?? []])
    state.ending = state.mic = null
    showMic(false)
  }

  function quiet() {
    unmic()
    hush()
    hold(false)
  }

  function soundFor(use) { if (navigator.audioSession) navigator.audioSession.type = use }

  const standsStill = () => !voice.held && voice.context.state !== 'running'

  function wake() {
    if (!voice.context) soundFor('playback')
    voice.context ??= new AudioContext()
    if (!standsStill()) return voice.isStuck = false
    if (voice.isStuck) startAgain()
    voice.context.resume().catch(() => {})
  }

  function startAgain() {
    const unheard = [...voice.playing.values()]
    voice.context.close().catch(() => {})
    voice.playing.clear()
    Object.assign(voice, {context: new AudioContext(), isStuck: false, playhead: 0})
    for (const {id, sound} of unheard) sing(id, sound)
  }

  function sing(id, sound) {
    const source = voice.context.createBufferSource()
    source.buffer = sound
    source.connect(voice.context.destination)
    source.onended = () => { if (voice.playing.delete(source)) send({type: 'played', id}) }
    voice.playhead = Math.max(voice.playhead, voice.context.currentTime)
    source.start(voice.playhead)
    voice.playhead += sound.duration
    voice.playing.set(source, {id, sound})
  }

  function play(bytes) {
    const id = String(new DataView(bytes.buffer, bytes.byteOffset).getUint32(0)), round = voice.round
    voice.decoding = voice.decoding.then(async () => {
      const isWanted = () => voice.isOn || id === SAMPLE
      if (!isWanted()) return send({type: 'played', id})
      if (!voice.context) throw new Error('the page wasn’t tapped yet, so it may not play sound')
      const sound = await voice.context.decodeAudioData(bytes.slice(4).buffer)
      if (round !== voice.round) return
      if (!isWanted()) return send({type: 'played', id})
      sing(id, sound)
      if (standsStill()) retry(round)
    }).catch(error => {
      say('aside', `This browser couldn’t play part of her voice: ${error.message}`)
      send({type: 'played', id})
    })
  }

  async function retry(round) {
    const isSilent = () => !voice.isStuck && round === voice.round && voice.playing.size && standsStill()
    await Link.pause(STUCK)
    if (!isSilent()) return
    voice.context.resume().catch(() => {})
    await Link.pause(STUCK)
    if (!isSilent()) return
    voice.isStuck = true
    say('aside', 'Tap anywhere to hear her.')
  }

  function hold(on) {
    voice.held = on
    if (on) voice.context?.suspend()
    else voice.context?.resume()
  }

  function hush() {
    voice.round += 1
    endSound()
  }

  function skipSound() { for (const {id} of endSound()) send({type: 'played', id}) }

  function endSound() {
    const unheard = [...voice.playing.values()]
    for (const source of voice.playing.keys()) { source.onended = null; source.stop() }
    voice.playing.clear()
    voice.playhead = 0
    return unheard
  }

  function silence(tracks) {
    state.channel?.speak(null)
    tracks.forEach(track => track.stop())
    if (tracks.length) soundFor('playback')
  }

  function ready(isReady) {
    const words = document.getElementById('words')
    if (!words || words.disabled !== isReady) return
    if (!isReady && state.mic) talking(false)
    for (const id of ['words', 'mic', 'sendit']) document.getElementById(id).disabled = !isReady
    if (isReady) focus()
  }

  function head(look, text, changing = '') {
    const canvas = app.querySelector('.pill canvas'), said = document.getElementById('said')
    if (canvas) canvas.dataset.l = look
    if (!said) return
    document.getElementById('stop').disabled = !BUSY.includes(look)
    const unsure = document.createElement('span')
    unsure.className = 'un'
    unsure.textContent = changing && (text ? ' ' : '') + changing
    said.replaceChildren(text, unsure)
    toEnd(said)
  }

  const now = () => Date.now() / 1000 - SECONDS_FROM_1970_TO_2001
  const isApart = (at, before) => before === undefined || at - before > APART || dateOf(at).toDateString() !== dateOf(before).toDateString()

  function stamp(at) {
    const date = dateOf(at), made = document.createElement('time')
    made.textContent = `${dayName(date, {weekday: 'long', day: 'numeric', month: 'long'})}, ${date.toLocaleTimeString([], {hour: 'numeric', minute: '2-digit'})}`
    return made
  }

  function written({name, text, id, at}) {
    const line = document.createElement('p'), mark = MARKS[name]
    line.className = mark ? 'did' : ['you', 'aside'].includes(name) ? name : 'her'
    line.textContent = text
    if (mark) line.innerHTML = `<i style="color:${mark[1]}">${ic(mark[0])}</i><span>${line.innerHTML}</span>`
    Object.assign(line.dataset, {at, ...id && {id}})
    return line
  }

  function linesOf({name, detail, ...rest}) {
    const line = written({name, ...rest})
    if (!detail) return [line]
    if (name !== 'failed') return [line, written({...rest, name: detail === UNANSWERED ? 'aside' : 'you', text: detail})]
    const why = document.createElement('small')
    why.textContent = detail
    line.lastElementChild.append(why)
    return [line]
  }

  function put(line, list) {
    const at = Number(line.dataset.at), last = list.lastElementChild
    if (isApart(at, last ? Number(last.dataset.at) : undefined)) list.append(stamp(at))
    list.append(line)
  }

  function say(name, text, {id, at = now(), detail} = {}) {
    const chat = document.getElementById('chat')
    if (!chat) return
    const [line, answer] = linesOf({name, text, id, at, detail})
    if (answer?.className === 'you' && state.spoken) state.spoken.before(line)
    else for (const each of [line, answer]) if (each) put(each, chat)
    if (answer) state.spoken = null
    if (name === 'you' && state.card) state.spoken = line
    if (name === 'you' || !state.isReading) toEnd(chat)
    else document.getElementById('latest').hidden = false
  }

  function past({lines = [], on}) {
    const chat = document.getElementById('chat')
    if (!chat) return
    const known = new Set([...chat.querySelectorAll('p')].map(line => line.dataset.id)), made = document.createDocumentFragment()
    for (const line of lines.filter(line => !known.has(line.id)).flatMap(linesOf)) put(line, made)
    const first = chat.querySelector('p'), last = made.lastElementChild, before = first?.getBoundingClientRect().top
    if (first && last && !isApart(Number(first.dataset.at), Number(last.dataset.at))) first.previousElementSibling?.remove()
    chat.ariaLive = 'off'
    chat.prepend(made)
    setTimeout(() => { chat.ariaLive = 'polite' }, UNREAD_ALOUD)
    if (state.isReading && first) chat.scrollTop += first.getBoundingClientRect().top - before
    else toEnd(chat)
    state.hasOlder = on === true
    askForOlder()
  }

  function askForOlder() {
    if (!state.hasOlder || document.getElementById('chat').scrollTop >= NEAR_TOP) return
    state.hasOlder = false
    send({type: 'past'})
  }

  function cleared() {
    Object.assign(state, {isReading: false, hasOlder: false, spoken: null})
    document.getElementById('chat')?.replaceChildren()
    for (const waiting of document.querySelectorAll('#latest')) waiting.hidden = true
  }

  const isAtEnd = list => list.scrollHeight - list.scrollTop - list.clientHeight < 40

  function makeRoom() { document.getElementById('view')?.classList.toggle('bare', !state.screen && !state.picture) }

  function toEnd(list) { list.scrollTop = list.scrollHeight }

  function picture(bytes) {
    if (state.screen) draw(bytes)
    else state.asking = bytes
  }

  function drop(image) {
    if (!image) return
    image.remove()
    URL.revokeObjectURL(image.src)
  }

  function hide() {
    state.picture = null
    drop(document.querySelector('.shot'))
    makeRoom()
  }

  function over() {
    state.card = null
    document.getElementById('asked')?.replaceChildren()
    if (!state.screen) hide()
  }

  async function draw(bytes) {
    const image = new Image(), place = document.getElementById('view')
    if (!place) return
    image.className = 'shot'
    image.alt = `A picture of ${state.mac}’s screen`
    image.decoding = 'sync'
    image.src = URL.createObjectURL(new Blob([bytes], {type: 'image/jpeg'}))
    state.picture = image
    await image.decode()
    if (state.picture !== image) return URL.revokeObjectURL(image.src)
    const old = place.querySelector('.shot')
    place.style.setProperty('--shape', `${image.naturalWidth}/${image.naturalHeight}`)
    place.append(image)
    drop(old)
    makeRoom()
  }

  async function proof(message) {
    try {
      const got = await verified(Link.unbase64(message.challenge), state.passkey), answer = {type: 'answer', id: message.id, yes: true, ...signed(got)}
      return message.lock ? {...answer, opening: await openingOf(message.lock, secrets(got).unlock)} : answer
    } catch {
      return null
    }
  }

  function locked(message) {
    if (!message.on) return gate.hidden = Boolean(state.visit)
    unmic()
    over()
    card('speaking', 'Your Mac is locked', message.text, message.challenge ? {main: button('unlock', 'Unlock it'), hint: 'Its password stays on your Mac', unlock: async event => {
      const pressed = event.currentTarget
      pressed.disabled = true
      const signed = await proof(message)
      if (!signed) return pressed.disabled = false
      pressed.textContent = 'Unlocking…'
      send(signed)
    }} : {})
  }

  function question(message) {
    const place = document.getElementById('asked')
    if (!place) return
    if (state.asking) draw(state.asking)
    state.asking = null
    Object.assign(state, {card: message.id, spoken: null})
    const asked = Date.now(), detail = message.detail && (state.changing ? `<span class="sub">${html(message.detail)}</span>` : `<q>${html(message.detail)}</q>`)
    place.innerHTML = `<div class="card"><b>${html(message.text)}</b>${message.button ? `<span class="sub">${html(message.button)}</span>` : ''}${detail ?? ''}${message.faceID ? '<span class="hint">Your passkey checks it’s you first.</span>' : ''}<div class="acts"><button class="b" id="no">${html(message.choices?.[0] ?? 'No')}</button><button class="b go" id="yes">${html(message.choices?.[1] ?? 'Yes')}</button></div></div>`
    const answer = async yes => {
      if (Date.now() - asked < 600) return
      state.spoken = null
      over()
      if (!yes || !message.faceID) return send({type: 'answer', id: message.id, yes})
      send(await proof(message) ?? {type: 'answer', id: message.id, yes: false})
    }
    document.getElementById('yes').addEventListener('click', () => answer(true))
    document.getElementById('no').addEventListener('click', () => answer(false))
  }

  async function start() {
    tick(drawLines)
    linkRepository()
    for (const row of guide.querySelectorAll('[data-ic]')) {
      const words = row.querySelector('small')
      words.innerHTML = lines(words.innerHTML)
      row.insertAdjacentHTML('afterbegin', ic(row.dataset.ic))
    }
    document.getElementById('how').addEventListener('click', () => guide.showModal())
    guide.addEventListener('click', event => event.target === guide && guide.close())
    const needs = await missing()
    if (needs.length) return show('problem', 'Can’t connect', `This browser lacks ${needs.join(', ')}. Use a current Safari or Chrome.`)
    const secret = invitation(location.href)
    if (secret) pair(secret)
    else signIn()
  }

  window.addEventListener('hashchange', () => { if (invitation(location.href)) location.reload() })
  window.addEventListener('pageshow', () => state.signals?.wake())
  for (const gesture of ['click', 'touchend', 'keydown']) document.addEventListener(gesture, wake, true)
  start()
})()
