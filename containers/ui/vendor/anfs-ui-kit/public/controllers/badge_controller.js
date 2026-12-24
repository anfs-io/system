import { Controller } from "../vendor/stimulus.js"
import { setBadge } from "../pwa.js"

// What waits on the person, on the installed app's icon (anfs-k8nhl): on <body> (Views::Shell's
// badge_count), so every Turbo render sets it again (a visit brings a new body; a refresh morphs
// the value); cleared at 0; nothing where the browser has no Badging API.
export default class extends Controller {
  static values = { count: Number }

  countValueChanged() { setBadge(navigator, this.countValue) }
}
