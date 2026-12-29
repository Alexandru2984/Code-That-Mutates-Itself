import {compileCreature, drawCreature, readColors} from './creature.mjs'
import {GUESSES, pending, predict, readPredictions, resolve, right, score, writePredictions} from './predictions.mjs'

const node = (tag, text, className) => { const el = document.createElement(tag); if (text !== undefined) el.textContent = text; if (className) el.className = className; return el }
const storage = () => { try { return localStorage } catch (_) { return {getItem: () => null, setItem() { throw Error('blocked') }} } }

export const Watchlist = {
  key: 'evolving-minds:watchlist:v1',
  mounted() {
    this.restore = raw => {
      let ids = []
      try { ids = JSON.parse(raw || '[]') } catch (_) { /* Damaged storage never prevents observing. */ }
      ids = Array.isArray(ids) ? ids.filter(id => typeof id === 'string').slice(0, 12) : []
      this.pushEvent('restore_watchlist', {ids}, reply => { this.synced = !!reply?.restored })
    }
    this.restore(storage().getItem(this.key))
    this.onStorage = event => { if (event.key === this.key) this.restore(event.newValue) }
    window.addEventListener('storage', this.onStorage)
  },
  // A new connection starts with an empty list on the server. Nothing may be
  // saved until the server knows the stored one again.
  disconnected() { this.synced = false },
  reconnected() { this.restore(storage().getItem(this.key)) },
  updated() {
    if (!this.synced) return
    try { storage().setItem(this.key, this.el.dataset.watchlist) } catch (_) { /* Private mode. */ }
  },
  destroyed() { window.removeEventListener('storage', this.onStorage) }
}

export const Dialog = {
  mounted() {
    this.previousFocus = document.activeElement
    document.documentElement.classList.add('has-dialog')
    this.dialog = this.el.querySelector('[role=dialog]')
    requestAnimationFrame(() => this.dialog.focus({preventScroll: true}))
    this.onKey = event => {
      if (event.key === 'Escape') { event.preventDefault(); this.pushEvent(this.el.dataset.closeEvent, {}) }
      if (event.key !== 'Tab') return
      const elements = [...this.dialog.querySelectorAll('a[href],button:not([disabled]),input,select,summary,[tabindex="0"]')].filter(el => el.getClientRects().length)
      const first = elements[0], last = elements.at(-1), current = document.activeElement
      if (!first) { event.preventDefault(); this.dialog.focus() }
      else if (event.shiftKey && (current === first || current === this.dialog)) { event.preventDefault(); last.focus() }
      else if (!event.shiftKey && (current === last || !this.dialog.contains(current))) { event.preventDefault(); first.focus() }
    }
    document.addEventListener('keydown', this.onKey)
  },
  destroyed() {
    document.removeEventListener('keydown', this.onKey)
    document.documentElement.classList.remove('has-dialog')
    if (this.previousFocus?.isConnected) this.previousFocus.focus({preventScroll: true})
  }
}

export const ShareLink = {
  mounted() {
    const label = this.el.textContent
    this.el.addEventListener('click', async () => {
      const url = location.href
      try {
        if (navigator.share && matchMedia('(pointer: coarse)').matches) { await navigator.share({title: document.title, url}); return }
        await navigator.clipboard.writeText(url)
        this.el.textContent = 'Link copied'
      } catch (error) {
        if (error.name === 'AbortError') return
        this.el.textContent = 'Copy the address bar'
      }
      setTimeout(() => { this.el.textContent = label }, 2500)
    })
  }
}

// A portrait worth posting: the mind on the current pond colour, with its numbers.
export const SpecimenCard = {
  mounted() {
    this.el.addEventListener('click', async () => {
      const mind = JSON.parse(this.el.dataset.mind), colors = readColors(document.querySelector('.habitat') ?? this.el)
      const canvas = document.createElement('canvas'), context = canvas.getContext('2d'), width = canvas.width = 1080, height = canvas.height = 1350
      await Promise.all(['600 96px Jost', '40px "Atkinson Hyperlegible Next"'].map(font => document.fonts.load(font))).catch(() => {})
      context.fillStyle = colors.pond; context.fillRect(0, 0, width, height)
      drawCreature(context, compileCreature({seed: mind.id, tribe: mind.tribe, aggression: mind.aggression, curiosity: mind.curiosity}), {x: width / 2, y: 560, size: 300, energy: mind.energy, colors, look: [0.2, 0.3]})
      context.fillStyle = colors['pond-ink']; context.textAlign = 'center'
      const write = (text, y, size, font = '"Atkinson Hyperlegible Next", sans-serif', weight = 400) => { do { context.font = `${weight} ${size}px ${font}`; size -= 4 } while (context.measureText(text).width > width - 120 && size > 24); context.fillText(text, width / 2, y) }
      const percent = share => `${Math.round(share * 100)}%`
      write(mind.name, 1040, 120, 'Jost, sans-serif', 600)
      write(`${mind.tribe === 'umbra' ? 'Umbra' : 'Solari'} ${mind.kind.toLowerCase()}, generation ${mind.generation}`, 1110, 44)
      write(`Aggression ${percent(mind.aggression)}   Curiosity ${percent(mind.curiosity)}`, 1172, 40)
      write(location.host, 1280, 36, 'Jost, sans-serif', 600)
      const blob = await new Promise(done => canvas.toBlob(done, 'image/png'))
      if (!blob) return
      const file = new File([blob], `${mind.name.replace(/[^\p{L}\p{N}-]+/gu, '-').toLowerCase()}.png`, {type: 'image/png'})
      try {
        if (matchMedia('(pointer: coarse)').matches && navigator.canShare?.({files: [file]})) { await navigator.share({files: [file], url: location.href}); return }
      } catch (error) { if (error.name === 'AbortError') return }
      const link = document.createElement('a'), url = URL.createObjectURL(blob)
      link.href = url; link.download = file.name; document.body.append(link); link.click(); link.remove()
      setTimeout(() => URL.revokeObjectURL(url), 5000)
    })
  }
}

export const Countdown = {
  mounted() { this.tick(); this.timer = setInterval(() => this.tick(), 1000) },
  updated() { this.tick() },
  destroyed() { clearInterval(this.timer) },
  tick() {
    const left = Math.round((Number(this.el.dataset.until) - Date.now()) / 1000)
    // Clocks differ, so an impossible value says "a moment" instead of a wrong number.
    this.el.textContent = left > 0 && left < 3600 ? `${Math.floor(left / 60)}:${String(left % 60).padStart(2, '0')}` : 'a moment'
  }
}

export const Prediction = {
  mounted() {
    const {id, name} = this.el.dataset, note = this.el.querySelector('[data-prediction-note]')
    const show = () => {
      const open = pending(readPredictions(storage())).find(entry => entry.id === id)
      for (const button of this.el.querySelectorAll('[data-guess]')) { button.disabled = !!open; button.setAttribute('aria-pressed', String(open?.guess === button.dataset.guess)) }
      if (open) note.textContent = `You guessed ${GUESSES[open.guess].label} from ${new Date(open.at * 1000).toLocaleTimeString([], {hour: '2-digit', minute: '2-digit'})}. The result will appear next to the journal.`
    }
    this.el.addEventListener('click', event => {
      const guess = event.target.closest('[data-guess]')?.dataset.guess
      if (!guess) return
      const before = readPredictions(storage()), after = predict(before, {id, name, guess}, Date.now() / 1000)
      if (after === before) note.textContent = 'You already have 20 open predictions. Wait for some of them to be decided.'
      else if (!writePredictions(storage(), after)) note.textContent = 'This browser does not allow the site to store your prediction.'
      else { show(); window.dispatchEvent(new Event('minds:predicted')) }
    })
    show()
  }
}

export const Predictions = {
  mounted() {
    this.render = () => {
      const entries = readPredictions(storage()), {right: hits, decided, open} = score(entries)
      this.el.hidden = !entries.length
      this.el.querySelector('[data-score]').textContent = decided ? `${hits} of ${decided} right${open ? `, ${open} still open` : ''}.` : `${open} open. You will see the result here.`
      this.el.querySelector('[data-list]').replaceChildren(...entries.slice(0, 8).map(entry => {
        const item = node('li'), link = node('a', entry.name)
        link.href = `/?mind=${encodeURIComponent(entry.id)}`
        const lived = entry.lived === undefined ? '' : entry.lived < 60 ? `${entry.lived} s` : `${Math.round(entry.lived / 60)} min`
        item.append(link, node('span', entry.lived === undefined ? `You said ${GUESSES[entry.guess].label}` : `${right(entry) ? 'Right' : 'Wrong'}: ${lived}, you said ${GUESSES[entry.guess].label}`, entry.lived === undefined ? '' : right(entry) ? 'is-right' : 'is-wrong'))
        return item
      }))
    }
    this.check = () => {
      const ids = pending(readPredictions(storage())).map(entry => entry.id)
      if (ids.length) this.pushEvent('fates', {ids}, reply => {
        // Over the event budget the server refuses without an answer; the next round asks again.
        const fates = reply?.fates
        if (!fates) return
        const before = readPredictions(storage()), after = resolve(before, fates)
        if (JSON.stringify(before) !== JSON.stringify(after)) { writePredictions(storage(), after); this.render() }
      })
    }
    this.render(); this.check()
    this.timer = setInterval(this.check, 15_000)
    window.addEventListener('minds:predicted', this.render); window.addEventListener('storage', this.render)
  },
  destroyed() { clearInterval(this.timer); window.removeEventListener('minds:predicted', this.render); window.removeEventListener('storage', this.render) }
}

export const Chart = {
  mounted() { this.read(); this.bind() },
  updated() { this.read(); this.bind() },
  read() { this.points = JSON.parse(this.el.dataset.points) },
  bind() {
    const plot = this.el.querySelector('.plot')
    if (!plot || plot.dataset.bound) return
    plot.dataset.bound = 'true'
    const line = plot.querySelector('.crosshair'), tip = plot.querySelector('.chart-tip')
    const hide = () => { line.hidden = tip.hidden = true }
    plot.addEventListener('pointerleave', hide)
    plot.addEventListener('pointermove', event => {
      const box = plot.getBoundingClientRect(), share = (event.clientX - box.left) / box.width
      const [at, label, ...series] = this.points.reduce((best, point) => Math.abs(point[0] - share) < Math.abs(best[0] - share) ? point : best)
      line.style.left = `${at * 100}%`; line.hidden = false
      tip.replaceChildren(node('strong', `${label} UTC`), ...series.map(([name, value, colour]) => { const row = node('span', `${name} `, `key ${colour}`); row.append(node('b', value)); return row }))
      tip.hidden = false
      tip.style.left = `${Math.max(0, Math.min(box.width - tip.offsetWidth, at * box.width - tip.offsetWidth / 2))}px`
    })
  }
}
