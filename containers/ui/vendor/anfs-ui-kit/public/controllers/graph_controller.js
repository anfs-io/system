import { Controller } from "../vendor/stimulus.js"
import { lit, pathOf, withParam } from "../graph.js"

// The item graph's map (Views::GraphMap; elk Q5): a click or Enter on a card selects it, lights its
// path (the card, its ancestors and descendants, from the ids each card carries) and its edges,
// rewrites the bar from the card's data (its link, which opens the peek; its reasons; Show
// blocker), and keeps ?at=<id> in the address. No round trip: the server drew the first selection.
// A card is in the map and in the narrow list both (one is hidden by the container query): both
// are marked.
export default class extends Controller {
  static targets = ["card", "edge", "link", "reasons", "blocker"]

  select(event) {
    this.choose(event.currentTarget.dataset.id)
  }

  // Show blocker: the first blocker on the map, selected, focused and scrolled into view
  showBlocker(event) {
    this.choose(event.currentTarget.dataset.id, { focus: true })
  }

  choose(id, { focus = false } = {}) {
    const cards = this.cardTargets.filter((card) => card.dataset.id === id)
    if (!cards.length) return
    const card = cards[0]
    const path = pathOf(card.dataset)
    for (const other of this.cardTargets) {
      other.setAttribute("aria-pressed", String(other.dataset.id === id))
      other.dataset.path = String(path.has(other.dataset.id))
    }
    for (const edge of this.edgeTargets) edge.dataset.lit = String(lit(path, edge.dataset.from, edge.dataset.to))
    this.bar(card)
    history.replaceState(history.state, "", withParam(location.href, "at", id))
    if (focus) {
      const shown = cards.find((each) => each.getClientRects().length) ?? card
      shown.focus({ preventScroll: true })
      shown.scrollIntoView?.({ block: "nearest", inline: "nearest" })
    }
  }

  bar(card) {
    const { id, title, href, reasons, blocker } = card.dataset
    if (this.hasLinkTarget) {
      this.linkTarget.href = href
      this.linkTarget.dataset.peek = id
      this.linkTarget.textContent = `${id} · ${title} ↗`
    }
    if (this.hasReasonsTarget) this.reasonsTarget.textContent = reasons
    if (this.hasBlockerTarget) {
      this.blockerTarget.hidden = !blocker
      this.blockerTarget.dataset.id = blocker ?? ""
    }
  }
}
