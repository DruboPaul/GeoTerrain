# run.R - Launcher
library(shiny)

# Force launch in system default browser
# Use port 5000 or allow random available port
runApp(
  appDir = getwd(),
  launch.browser = TRUE
)
