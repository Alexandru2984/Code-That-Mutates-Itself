import {Socket} from 'phoenix'
import {LiveSocket} from 'phoenix_live_view'
import topbar from '../vendor/topbar'
import {Habitat} from './habitat'
import * as hooks from './hooks'
import './mind_figure'
import {initPwa} from './pwa_client'

const csrfToken = document.querySelector("meta[name='csrf-token']").content
const liveSocket = new LiveSocket('/live', Socket, {
  longPollFallbackMs: 2500,
  params: {_csrf_token: csrfToken},
  hooks: {...hooks, Habitat}
})

topbar.config({barColors: {0: '#ff7a2f'}, shadowColor: 'rgba(0, 0, 0, 0)'})
window.addEventListener('phx:page-loading-start', () => topbar.show(300))
window.addEventListener('phx:page-loading-stop', () => topbar.hide())
window.addEventListener('minds:scroll', event => event.target.scrollIntoView({block: 'start'}))
liveSocket.connect()
initPwa()
