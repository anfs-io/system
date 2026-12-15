import { application } from "/app.js"

application.register("hello--wave", class extends (await import("/vendor/stimulus.js")).Controller {})
