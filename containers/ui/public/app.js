import "./vendor/turbo.js"
import { Application } from "./vendor/stimulus.js"
import AccordionController from "./controllers/accordion_controller.js"
import FilterController from "./controllers/filter_controller.js"
import HelpController from "./controllers/help_controller.js"
import LocalTimeController from "./controllers/local_time_controller.js"
import SortController from "./controllers/sort_controller.js"
import TipController from "./controllers/tip_controller.js"

const application = Application.start()
application.register("accordion", AccordionController)
application.register("filter", FilterController)
application.register("help", HelpController)
application.register("local-time", LocalTimeController)
application.register("sort", SortController)
application.register("tip", TipController)
