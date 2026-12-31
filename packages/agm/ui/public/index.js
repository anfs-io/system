// agm's plugin's controllers (rugby: Launch agent, a session's page), on the ui's Stimulus
// application (anfs/ui's app.js exports it), named <plugin>--<name>.
import { application } from "/app.js"
import RefreshController from "./refresh_controller.js"
import LaunchController from "./launch_controller.js"
import LaunchingController from "./launching_controller.js"
import MessageController from "./message_controller.js"

application.register("harnesses--refresh", RefreshController)
application.register("harnesses--launch", LaunchController)
application.register("harnesses--launching", LaunchingController)
application.register("harnesses--message", MessageController)
