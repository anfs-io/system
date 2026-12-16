import { Controller } from "../vendor/stimulus.js"

// The phone's sort (Views::SortSelect, anfs-6vcb): a GET form of the column and the order, sent as
// soon as either changes (a Turbo visit, in the page's frame when the form names one). Without JS
// its Sort button sends it.
export default class extends Controller {
  submit() {
    this.element.requestSubmit()
  }
}
