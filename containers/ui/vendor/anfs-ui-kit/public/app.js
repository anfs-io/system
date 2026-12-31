import "./vendor/turbo.js"
import { Application } from "./vendor/stimulus.js"
import { registerWorker } from "./pwa.js"
import { install as installWriteErrors } from "./write_errors.js"
import AccordionController from "./controllers/accordion_controller.js"
import BadgeController from "./controllers/badge_controller.js"
import CopyController from "./controllers/copy_controller.js"
import DiagramController from "./controllers/diagram_controller.js"
import DismissController from "./controllers/dismiss_controller.js"
import FacetsController from "./controllers/facets_controller.js"
import FilterController from "./controllers/filter_controller.js"
import FilterSidebarController from "./controllers/filter_sidebar_controller.js"
import GraphController from "./controllers/graph_controller.js"
import HelpController from "./controllers/help_controller.js"
import HistoryController from "./controllers/history_controller.js"
import KeysController from "./controllers/keys_controller.js"
import LinkStatusController from "./controllers/link_status_controller.js"
import LocalTimeController from "./controllers/local_time_controller.js"
import JumpController from "./controllers/jump_controller.js"
import PeekController from "./controllers/peek_controller.js"
import PushController from "./controllers/push_controller.js"
import BannerController from "./controllers/banner_controller.js"
import RailController from "./controllers/rail_controller.js"
import ReloadController from "./controllers/reload_controller.js"
import RestartController from "./controllers/restart_controller.js"
import SearchClearController from "./controllers/search_clear_controller.js"
import SortController from "./controllers/sort_controller.js"
import SortFormController from "./controllers/sort_form_controller.js"
import TipController from "./controllers/tip_controller.js"
import RubyUiComboboxController from "./controllers/ruby_ui/combobox_controller.js"
import RubyUiDropdownMenuController from "./controllers/ruby_ui/dropdown_menu_controller.js"
import RubyUiThemeToggleController from "./controllers/ruby_ui/theme_toggle_controller.js"
import RubyUiToggleController from "./controllers/ruby_ui/toggle_controller.js"

// Exported for the plugins: a plugin's public/index.js does
//   import { application } from "/app.js"
// and registers its controllers named <plugin>--<name> (items--board).
export const application = Application.start()
application.register("accordion", AccordionController)
application.register("badge", BadgeController)
application.register("copy", CopyController)
application.register("diagram", DiagramController)
application.register("dismiss", DismissController)
application.register("facets", FacetsController)
application.register("filter", FilterController)
application.register("filter-sidebar", FilterSidebarController)
application.register("graph", GraphController)
application.register("help", HelpController)
application.register("history", HistoryController)
application.register("keys", KeysController)
application.register("link-status", LinkStatusController)
application.register("local-time", LocalTimeController)
application.register("jump", JumpController)
application.register("peek", PeekController)
application.register("push", PushController)
application.register("banner", BannerController)
application.register("rail", RailController)
application.register("reload", ReloadController)
application.register("restart", RestartController)
application.register("search-clear", SearchClearController)
application.register("sort", SortController)
application.register("sort-form", SortFormController)
application.register("tip", TipController)
// ruby_ui's components name their controllers ruby-ui--<name>: the ones copied from the gem
// (public/controllers/ruby_ui/) are registered so
application.register("ruby-ui--combobox", RubyUiComboboxController)
application.register("ruby-ui--dropdown-menu", RubyUiDropdownMenuController)
application.register("ruby-ui--theme-toggle", RubyUiThemeToggleController)
application.register("ruby-ui--toggle", RubyUiToggleController)

// A write that failed says so where the person acted (write_errors.js: every form's, in its dialog)
installWriteErrors(document, window)

// The installed web app's service worker (public/sw.js: the assets by content, the offline page,
// push notifications), where the browser has them in a secure context
registerWorker(navigator, window)
