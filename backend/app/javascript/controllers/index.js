import TabsController from "retro_ui/rails/controllers/tabs_controller"
import { application } from "controllers/application"
import { eagerLoadControllersFrom } from "@hotwired/stimulus-loading"
application.register("retro-ui--tabs", TabsController)
eagerLoadControllersFrom("controllers", application)
