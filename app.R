library(shiny)
library(sf)

# Fix PROJ database path issue (prevents 'empty srs' error)
# This ensures PROJ can find its database on macOS
proj_db_path <- system.file("proj", package = "sf")
if (nchar(proj_db_path) > 0 && dir.exists(proj_db_path)) {
    Sys.setenv(PROJ_LIB = proj_db_path)
}
library(terra)
library(gstat)
library(ggplot2)
library(viridis)
library(rayshader)
library(rgl)
library(sp)
library(raster)
library(zip)
library(bslib)
library(thematic)
library(shinycssloaders)
library(leaflet)
library(readxl)
library(dplyr)

options(rgl.useNULL = TRUE)
options(shiny.maxRequestSize = 200 * 1024^2) # Increase limit to 200MB

# ---------------------------------------------------------
# Modern "International Level" Theme using bslib
# ---------------------------------------------------------
my_theme <- bs_theme(
  version = 5,
  bootswatch = "flatly",
  primary = "#2c3e50",    # Deep Midnight Blue
  secondary = "#18bc9c",  # Teal Accent
  success = "#2ecc71",
  base_font = font_google("Inter"),
  heading_font = font_google("Poppins"),
  code_font = font_google("Fira Code")
)

# ---------------------------------------------------------
# UI Definition
# ---------------------------------------------------------
ui <- page_sidebar(
  theme = my_theme,
  title = "GeoTerrain 3D",
  
  sidebar = sidebar(
    title = "Controls",
    width = 320,
    class = "bg-light",
    
    radioButtons("app_mode", "Operation Mode", 
                 choices = c("Terrain Analysis", "Polygon Drawing"), 
                 selected = "Terrain Analysis",
                 inline = TRUE),
    hr(),

    # --- TERRAIN ANALYSIS MODE ---
    conditionalPanel(
      condition = "input.app_mode == 'Terrain Analysis'",
      fileInput("csv", "Upload Terrain CSV", accept = ".csv", placeholder = "Terrain Data"),
      
      accordion(
        open = "Map Config",
        accordion_panel(
          "Map Config",
          uiOutput("col_selectors"),
          actionButton("show_terrain", "Show Terrain", class = "btn-primary w-100", icon = icon("layer-group"))
        )
      ),
      
      hr(),
      
      selectInput("method", "Interpolation Method", c("IDW", "Kriging")),
      
      hr(),
      h5("Coordinate System"),
      radioButtons("coord_mode", "Input Mode:",
                   choices = c("General (Auto-Detect)" = "auto",
                               "Lat/Long (Specific CRS)" = "latlong",
                               "UTM / Projected" = "utm")),
                               
      conditionalPanel(
        condition = "input.coord_mode == 'latlong'",
        selectInput("crs_select", "Select CRS:", 
                    choices = c("WGS 84 (EPSG:4326)" = "4326",
                                "NAD83 (EPSG:4269)" = "4269",
                                "Other (Enter EPSG below)" = "other")),
        conditionalPanel(
          condition = "input.crs_select == 'other'",
          numericInput("custom_epsg_ll", "Enter EPSG Code:", value = 4326)
        )
      ),
      
      conditionalPanel(
        condition = "input.coord_mode == 'utm'",
        layout_columns(
          numericInput("utm_zone", "UTM Zone:", value = 46, min = 1, max = 60),
          radioButtons("utm_hemi", "Hemisphere:", choices = c("North" = "N", "South" = "S"), inline = TRUE)
        ),
        helpText("Input must be Easting/Northing in meters.")
      ),
      
      hr(),
      h5("Visual Settings"),
      layout_columns(
        numericInput("cellsize", "Grid Res (m)", value = 50, min = 1, max = 500),
        numericInput("contour", "Contour Int (m)", 10, 1, 100)
      ),
      layout_columns(
        checkboxInput("show_heatmap", "Show Heatmap", value = TRUE),
        selectInput("contour_color", "Contour Color", c("Black", "White", "Red"), selected="Black")
      )
    ),

    # --- POLYGON DRAWING MODE ---
    conditionalPanel(
      condition = "input.app_mode == 'Polygon Drawing'",
      h5("Polygon Drawing", class = "mt-3"),
      fileInput("boundary_csv", "Upload Boundary CSV/Excel", accept = c(".csv", ".xls", ".xlsx")),
      actionButton("show_boundary", "Show Polygon", class = "btn-info w-100", icon = icon("draw-polygon"))
    ),
    
    hr(),
    h5("Downloads", class = "mt-3"),
    uiOutput("dl_section")
  ),
  
  # Main Content Area using Cards and Tabs
  navset_card_underline(
    full_screen = TRUE,
    
    # 1. Spacer to push button to right
    nav_spacer(), 
    
    # 2. The Map Toggle Button in the "Ribbon"
    nav_item(actionButton("toggle_map", "Turn Map ON", class="btn-warning btn-sm", icon=icon("map"))),
    
    nav_panel(
      "2D Map",
      icon = icon("map"),
      card_body(
        withSpinner(leafletOutput("map2d", width = "100%", height = "600px"), type = 6, color = "#2c3e50")
      )
    ),
    
    nav_panel(
      "Interactive 3D",
      icon = icon("cube"),
      card_body(
        withSpinner(rglwidgetOutput("terrain3d", width = "100%", height = "600px"), type = 6, color = "#18bc9c")
      )
    ),
    
    nav_panel(
      "3D Contour Map", 
      icon = icon("layer-group"),
      card_body(
        withSpinner(rglwidgetOutput("contour3d", width = "100%", height = "600px"), type = 6, color = "#18bc9c")
      )
    ),
    
    nav_panel(
      "Logs",
      icon = icon("terminal"),
      card_body(
        verbatimTextOutput("log"),
        class = "bg-light font-monospace small"
      )
    )
  )
)

server <- function(input, output, session) {
  # Auto-theme ggplot
  # thematic_shiny() # Temporarily disabled to debug [object Object] error

  # ... (Server logic remains mostly identical, just ensuring logging continues) ...
  # [Existing Server Logic Below]
  
  log <- reactiveVal("Waiting for CSV upload...\n")
  vals <- reactiveValues(plot = NULL, data = NULL, out_dir = NULL, mode = "none")
  map_state <- reactiveVal(FALSE) # False = Blank/Off, True = On

  # Map Toggle Logic
  observeEvent(input$toggle_map, {
      current <- map_state()
      new_state <- !current
      map_state(new_state)
      
      if (new_state) {
          # Turn ON
          log("Turning Map ON (Hybrid)")
          updateActionButton(session, "toggle_map", label = "Turn Map OFF", icon = icon("eye-slash"))
          leafletProxy("map2d") %>% showGroup("Hybrid") 
      } else {
          # Turn OFF
          log("Turning Map OFF (Blank)")
          updateActionButton(session, "toggle_map", label = "Turn Map ON", icon = icon("map"))
          # Explicitly Switch to Blank
          leafletProxy("map2d") %>% 
            showGroup("Blank") %>%
            hideGroup("Hybrid") %>% 
            hideGroup("Satellite") %>% 
            hideGroup("Topographic") %>% 
            hideGroup("Street")
      }
  })

  # Read CSV and update dropdowns
  observeEvent(input$csv, {
    req(input$csv)
    tryCatch({
      df <- read.csv(input$csv$datapath)
      vals$data <- df
      cols <- names(df)
      
      # Smart default detection (case-insensitive) - Enhanced for Easting/Northing
      cols_lower <- tolower(cols)
      def_lat <- cols[grep("lat|north|northing|y", cols_lower)][1]
      def_lon <- cols[grep("lon|lng|east|easting|x", cols_lower)][1]
      def_elv <- cols[grep("elev|alt|z|height|rl", cols_lower)][1]
      
      output$col_selectors <- renderUI({
        tagList(
          selectInput("lat_opt", "Latitude Column", choices = cols, selected = def_lat),
          selectInput("lon_opt", "Longitude Column", choices = cols, selected = def_lon),
          selectInput("elv_opt", "Elevation Column", choices = cols, selected = def_elv)
        )
      })
      log("CSV loaded. Please verify column mapping above.\n")
    }, error = function(e) {
      log(paste("Error reading CSV:", e$message))
    })
  })

  observeEvent(input$show_terrain, {
    vals$mode <- "terrain"
    req(vals$data, input$lat_opt, input$lon_opt, input$elv_opt)
    
    # Progress Bar Start - Using bslib notification style ideally, but standard progress is fine
    withProgress(message = 'GeoTerrain Pipeline', value = 0, {
      
      log("Processing started...\n")
      incProgress(0.1, detail = "Preparing Geospatial Data...")

      tryCatch({
        df <- vals$data
        
        # Defensive Check: Ensure selected columns exist in CURRENT data (Race condition fix)
        if (!all(c(input$lat_opt, input$lon_opt, input$elv_opt) %in% names(df))) {
            msg <- "Selected columns not found in the uploaded file. Please verify the 'Map Config' dropdowns."
            log(msg)
            showNotification(msg, type = "error")
            return()
        }
        
        # Rename chosen columns to standard internal names
        log(paste("using columns:", input$lat_opt, input$lon_opt, input$elv_opt))
        df$latitude <- df[[input$lat_opt]]
        df$longitude <- df[[input$lon_opt]]
        df$elevation <- df[[input$elv_opt]]
        
        # Setup Temporary Directory for Outputs
        session_tmp <- file.path(tempdir(), "GeoTerrain_Output")
        if (!dir.exists(session_tmp)) dir.create(session_tmp, recursive = TRUE)
        vals$out_dir <- session_tmp 
        
        if(any(is.na(df$latitude)) || any(is.na(df$longitude))) {
          stop("Selected coordinate columns contain missing values (NA).")
        }
        
        log(paste("Total Raw Input Rows:", nrow(df)))

        # Coordinate System Handling Logic
        req_crs <- NULL
        log(paste("Mode:", input$coord_mode))
        
        # MODE 1: Auto-Detect (General)
        if (input$coord_mode == "auto") {
            log("Running Auto-Detect Logic...")
            # Heuristic Safety Check
            max_val <- max(c(abs(df$latitude), abs(df$longitude)), na.rm=TRUE)
            
            if (max_val > 360) {
               stop("Values are too large for Lat/Long (>360). These look like UTM coordinates. Please switch to 'UTM / Projected' mode.")
            }
            
            # Assume WGS84
            req_crs <- 4326
            log("Creating SF object (WGS84)...")
            pts <- st_as_sf(df, coords = c("longitude", "latitude"), crs = req_crs)
            
            # Auto-calculate UTM Zone for internal processing (Gridding requires meters)
            log("Calculating UTM Zone...")
            utm_zone <- floor((mean(df$longitude) + 180) / 6) + 1
            utm_crs <- paste0("EPSG:", 32600 + utm_zone) # Default North
             
            # Simple Hemisphere check
            if (mean(df$latitude) < 0) {
                utm_crs <- paste0("EPSG:", 32700 + utm_zone)
            }
            log(paste("Auto-detected UTM:", utm_crs))
            
            pts_utm <- st_transform(pts, utm_crs)
            
        } else if (input$coord_mode == "latlong") {
            log("Running Lat/Long Logic...")
            # MODE 2: Specific Lat/Long
            if (input$crs_select == "other") {
               req_crs <- as.numeric(input$custom_epsg_ll)
            } else {
               req_crs <- as.numeric(input$crs_select)
            }
            
            log(paste("Creating SF object with CRS:", req_crs))
            pts <- st_as_sf(df, coords = c("longitude", "latitude"), crs = req_crs)
            
            # Transform to Auto-UTM for processing
            log("Transforming to WGS84 for Zone calc...")
            pts_wgs <- st_transform(pts, 4326)
            coords_wgs <- st_coordinates(pts_wgs)
            
            utm_zone <- floor((mean(coords_wgs[,1]) + 180) / 6) + 1
            utm_crs <- paste0("EPSG:", 32600 + utm_zone)
            if (mean(coords_wgs[,2]) < 0) utm_crs <- paste0("EPSG:", 32700 + utm_zone)
            
            pts_utm <- st_transform(pts, utm_crs)
            
        } else if (input$coord_mode == "utm") {
            # MODE 3: User Specified UTM
            # Construct EPSG for UTM
            base_epsg <- if(input$utm_hemi == "N") 32600 else 32700
            utm_crs <- paste0("EPSG:", base_epsg + input$utm_zone)
            
            # Input is ALREADY in meters/projected
            pts_utm <- st_as_sf(df, coords = c("longitude", "latitude"), crs = utm_crs)
        }
        
        # Now pts_utm is our standard object for Gridding
        log(paste("Converting to Spatial vectors... (Pts:", nrow(pts_utm), ")"))
        pts_v <- vect(pts_utm)
        
        log(paste("Creating Raster Grid (", input$cellsize, "m resolution)..."))
        grid <- rast(ext(pts_v), resolution = input$cellsize, crs = utm_crs)
        
        # Memory safety check and Auto-Downsampling
        grid_cells <- ncol(grid) * nrow(grid)
        limit_cells <- 300000 
        
        if (grid_cells > limit_cells) {
           factor <- sqrt(grid_cells / limit_cells)
           new_res <- ceiling(input$cellsize * factor)
           
           log(paste("WARNING: Dataset too large (", format(grid_cells, big.mark=","), " cells)."))
           log(paste("Auto-adjusting resolution from", input$cellsize, "m to", new_res, "m to maintain performance.\n"))
           showNotification(paste("Dataset large! Auto-adjusted resolution to", new_res, "meters."), type = "warning", duration = 10)
           
           grid <- rast(ext(pts_v), resolution = new_res, crs = utm_crs)
           vals$res <- new_res 
        } else {
           vals$res <- input$cellsize
        }

        incProgress(0.3, detail = paste("Interpolating (", input$method, ")..."))

        # Interpolation
        if (input$method == "IDW") {
          tryCatch({
              log("Running IDW - gstat::idw calculation...")
              
              # Ensure Spatial Objects
              pts_sp <- as(pts_utm, "Spatial")
              
              # Convert terra rast to raster::raster with explicit CRS handling
              grid_raster <- raster::raster(grid)
              # Ensure CRS is set (fixes 'empty srs' error) - use numeric EPSG code
              raster_crs <- raster::crs(grid_raster)
              if (is.na(raster_crs) || is.null(raster_crs) || as.character(raster_crs) == "NA") {
                  epsg_num <- as.numeric(gsub("EPSG:", "", utm_crs))
                  raster::crs(grid_raster) <- raster::crs(paste0("+proj=utm +zone=", epsg_num - 32600, " +datum=WGS84 +units=m +no_defs"))
              }
              grd_sp <- as(grid_raster, "SpatialPixels")
              
              # Log input class
              log(paste("Locations class:", class(pts_sp)))
              log(paste("Newdata class:", class(grd_sp)))
              
              idw_out <- gstat::idw(elevation ~ 1, locations = pts_sp, newdata = grd_sp, idp = 2)
              
              log("IDW Calc done. Inspecting output...")
              log(paste("Output class:", class(idw_out)))
              
              if (inherits(idw_out, "SpatialPixelsDataFrame") || inherits(idw_out, "SpatialGridDataFrame")) {
                  log(paste("Output names:", paste(names(idw_out), collapse=", ")))
                  # Check if var1.pred exists
                  if (!"var1.pred" %in% names(idw_out)) {
                      stop("IDW output missing 'var1.pred'. Columns found: ", paste(names(idw_out), collapse=","))
                  }
                  dem <- rast(idw_out["var1.pred"])
                  # Set CRS on output raster
                  crs(dem) <- utm_crs
              } else {
                  # Fallback for sf/stars
                  dem <- rast(idw_out)
                  # Set CRS on output raster
                  crs(dem) <- utm_crs
              }
              
              uncertainty <- NULL
              log("IDW complete. Raster created.")
          }, error = function(e) { 
             log(paste("IDW CRITICAL FAILURE:", e$message))
             stop(paste("IDW Failed:", e$message)) 
          })
          
        } else {
          log("Running Kriging Interpolation...")
          tryCatch({
              # Convert terra rast to raster::raster with explicit CRS handling (same as IDW)
              grid_raster <- raster::raster(grid)
              raster_crs <- raster::crs(grid_raster)
              if (is.na(raster_crs) || is.null(raster_crs) || as.character(raster_crs) == "NA") {
                  epsg_num <- as.numeric(gsub("EPSG:", "", utm_crs))
                  raster::crs(grid_raster) <- raster::crs(paste0("+proj=utm +zone=", epsg_num - 32600, " +datum=WGS84 +units=m +no_defs"))
              }
              vgm_fit <- fit.variogram(variogram(elevation ~ 1, as(pts_utm, "Spatial")), vgm("Sph"))
              kr <- krige(elevation ~ 1, as(pts_utm, "Spatial"), as(grid_raster, "SpatialPixels"), model = vgm_fit)
              dem <- rast(kr["var1.pred"])
              # Set CRS on output raster
              crs(dem) <- utm_crs
              uncertainty <- rast(kr["var1.var"])
              # Set CRS on output raster
              crs(uncertainty) <- utm_crs
              unc_path <- file.path(session_tmp, "kriging_uncertainty.tif")
              writeRaster(uncertainty, unc_path, overwrite = TRUE)
              log("Kriging complete.")
          }, error = function(e) { stop(paste("Kriging Failed:", e$message)) })
        }
        
        # SMOOTHING STEP
        log("Applying terrain smoothing to reduce spikes...\n")
        dem <- terra::focal(dem, w=3, fun=mean, na.rm=TRUE) 
        names(dem) <- "elevation"

        # Save DEM
        dem_path <- file.path(session_tmp, "DEM.tif")
        writeRaster(dem, dem_path, overwrite = TRUE)

        incProgress(0.6, detail = "Generating Contours & Visuals...")
        Sys.sleep(0.5)

        # Contours - Safe Generation with Fallback
        contours <- NULL
        tryCatch({
          if (all(is.na(values(dem)))) {
              stop("Terrain is empty (all values are NA). Check your CSV coordinates.")
          }

          # Use global() for safer min/max extraction (returns data.frame)
          min_df <- terra::global(dem, "min", na.rm=TRUE)
          max_df <- terra::global(dem, "max", na.rm=TRUE)
          
          # Extract first column value
          min_v <- as.numeric(min_df[1, 1])
          max_v <- as.numeric(max_df[1, 1])
          
          if (!is.finite(min_v) || !is.finite(max_v)) {
              stop("Terrain contains infinite or invalid elevation values.")
          }
          
          if (max_v > min_v) {
                # Normal Case
                min_v <- floor(min_v)
                max_v <- ceiling(max_v)
                lvls <- seq(min_v, max_v, by = input$contour)
                
                log(paste("Generating contours. Range:", min_v, "-", max_v, "m. Intervals:", length(lvls)))
                
                if(length(lvls) < 1) {
                   lvls <- c(min_v, max_v) # Fallback
                }
                
                contours <- as.contour(dem, levels = lvls)
                
                # Check output
                if (length(contours) == 0) {
                    msg <- paste0("No contours generated. Range (", round(max_v - min_v, 1), "m) is smaller than Interval (", input$contour, "m).")
                    log(msg)
                    showNotification(msg, type = "warning", duration = 10)
                    contours <- NULL 
                }
          } else {
                # Flat Terrain
                log("Terrain is flat (Min == Max). No contours possible.")
                showNotification("Terrain is completely flat. No contours generated.", type = "message")
                contours <- NULL
          }
          
          if (!is.null(contours)) {
            contour_path <- file.path(session_tmp, "contours.shp")
            # Ensure valid geom before saving
            contours <- st_make_valid(st_as_sf(contours))
            st_write(contours, contour_path, delete_layer = TRUE, quiet = TRUE)
          }
          
        }, error = function(e) {
          log(paste("Contour Failure:", e$message))
          showNotification(paste("Contour Generation Failed:", e$message), type = "error", duration = 15)
          contours <- NULL
        })
        
        # Save Data for Reactive Rendering
        vals$dem <- dem
        vals$contours <- contours
        vals$n_points <- nrow(pts_utm)
        vals$method_name <- input$method
        
        incProgress(0.9, detail = "Rendering 3D Model...")

        incProgress(0.9, detail = "Rendering 3D Model...")

        # 3D Map Prep
        elmat <- raster_to_matrix(dem)
        vals$elmat <- elmat
        vals$contours <- contours
        log(paste("Processing complete. Files saved to temp:", session_tmp))
        
        # Note: In bslib navset_card, we don't need updateTabsetPanel if users just click, 
        # but we can try to switch tab if needed. The id is usually implicitly handled or we set it.
        # navset_card_underline(id = "main_tabs", ...)
        # We didn't set ID in UI, so let's skip auto-switching or fix UI ID.
        
      }, error = function(e) {
        log(paste("Error:", e$message))
        showNotification(paste("Error:", e$message), type = "error")
      })
    }) # End Progress
  })

  # BOUNDARY FILE PROCESSING
  observeEvent(input$show_boundary, {
    vals$mode <- "boundary"
    req(input$boundary_csv)
    file <- input$boundary_csv
    ext <- tools::file_ext(file$name)
    
    tryCatch({
      if (tolower(ext) == "csv") {
        df <- read.csv(file$datapath)
      } else if (tolower(ext) %in% c("xls", "xlsx")) {
        df <- read_excel(file$datapath)
      } else {
        stop("Invalid file format. Please upload .csv or .xlsx")
      }
      
      # Clean column names
      colnames(df) <- trimws(colnames(df))
      
      # Flexible Column Detection
      cols <- colnames(df)
      col_grp <- cols[grep("group", tolower(cols))][1]
      col_x <- cols[grep("easting|x|lon", tolower(cols))][1]
      col_y <- cols[grep("northing|y|lat", tolower(cols))][1]
      
      if (any(is.na(c(col_grp, col_x, col_y)))) {
        stop(paste("Required columns not found (Group, Easting, Northing). Found:", paste(cols, collapse=", ")))
      }
      
      # Handle Merged Cells (Fill Down / LOCF)
      # If Group is NA or empty string, take value from row above
      grp_vals <- df[[col_grp]]
      for (i in 2:length(grp_vals)) {
          if (is.na(grp_vals[i]) || grp_vals[i] == "") {
              grp_vals[i] <- grp_vals[i-1]
          }
      }
      df[[col_grp]] <- grp_vals
      
      # Filter out rows that really have no data coordinates (header/footer noise)
      df <- df[!is.na(df[[col_x]]) & !is.na(df[[col_y]]), ]
      
      # AUTO-CLOSE POLYGONS: Ensure last point == first point for each group
      df_split <- split(df, df[[col_grp]])
      df_list <- lapply(df_split, function(d) {
          if (nrow(d) > 2) { # Only close if we have at least a triangle
              first_x <- d[[col_x]][1]
              first_y <- d[[col_y]][1]
              last_x <- d[[col_x]][nrow(d)]
              last_y <- d[[col_y]][nrow(d)]
              
              if ((first_x != last_x) || (first_y != last_y)) {
                  d <- rbind(d, d[1, ])
              }
          }
          return(d)
      })
      df <- do.call(rbind, df_list)
      
      # Determine CRS (Heuristic based on X value)
      sample_x <- mean(df[[col_x]], na.rm=TRUE)
      curr_crs <- if (sample_x > 360) {
         # Assume UTM based on input
         zone <- input$utm_zone
         hemi <- if (!is.null(input$utm_hemi)) input$utm_hemi else "N"
         epsg_code <- paste0("32", if(hemi == "N") "6" else "7", sprintf("%02d", zone))
         st_crs(as.numeric(epsg_code))
      } else {
         st_crs(4326)
      }
      
      # Create SF Object
      pts_sf <- st_as_sf(df, coords = c(col_x, col_y), crs = curr_crs)
      
      # Points -> Polygons
      # Assumes points are ordered correctly in file
      poly_sf <- pts_sf %>%
        dplyr::group_by(!!sym(col_grp)) %>%
        dplyr::summarize(geometry = st_combine(geometry), .groups="drop") %>%
        st_cast("LINESTRING") %>%
        st_cast("POLYGON")
      
      vals$boundary <- poly_sf
      vals$boundary_points <- pts_sf
      
      showNotification("Boundary Polygons loaded!", type = "message")
      log(paste("Boundary loaded:", nrow(poly_sf), "polygons."))
      
    }, error = function(e) {
      log(paste("Boundary Import Error:", e$message))
      showNotification(paste("Boundary Error:", e$message), type = "error")
      vals$boundary <- NULL
    })
  })

  # NEW: Reactive 2D Map Renderer (Instant Visual Updates)
  # NEW: Reactive Plot Engine (Best Practice)
  visual_plot <- reactive({
    req(!is.null(vals$dem) || !is.null(vals$boundary))
    
    tryCatch({
        p <- NULL
        
        # Case 1: DEM Exists
        if (!is.null(vals$dem)) {
             dem_df <- as.data.frame(vals$dem, xy = TRUE)
             p <- ggplot(dem_df)
             
             # Layer 1: Heatmap
             if (isTRUE(input$show_heatmap)) {
                p <- p + geom_raster(aes(x, y, fill = elevation)) +
                     scale_fill_viridis(name = "Elevation (m)")
             } else {
                p <- p + theme_void() 
             }
             
             # Setup base themes
             p <- p + coord_sf() + theme_minimal(base_size = 14)
             
        } else {
             # Case 2: Only Boundary Exists (No DEM)
             p <- ggplot() + theme_minimal(base_size = 14) + coord_sf()
        }
        
        # Labels
        n_pts <- if(!is.null(vals$n_points)) format(vals$n_points, big.mark=",") else "0"
        m_name <- if(!is.null(vals$method_name)) vals$method_name else "IDW"
        title_txt <- if (!is.null(vals$dem)) paste0("Map - ", m_name, " (n=", n_pts, ")") else "Boundary Map"
        
        p <- p + labs(title = title_txt, x = "Easting", y = "Northing")
    
        # Layer 2: Contours (Only if DEM existed)
        if (!is.null(vals$contours)) {
           c_col <- input$contour_color
           sf_contours <- st_as_sf(vals$contours)
           if (nrow(sf_contours) > 0) {
               p <- p + geom_sf(data = sf_contours, color = c_col, size = 0.8, alpha = 1.0, inherit.aes = FALSE)
           }
        }
        
        # Layer 3: Boundary
        if (!is.null(vals$boundary)) {
            p <- p + geom_sf(data = vals$boundary, fill = NA, color = "blue", size = 1.2, inherit.aes = FALSE)
        }
        
        p
        
    }, error = function(e) {
       log(paste("Plot Gen Error:", e$message))
       NULL
    })
  })

  output$map2d <- renderLeaflet({
    # Require EITHER DEM OR Boundary (Fixing NULL || NULL error)
    req(!is.null(vals$dem) || !is.null(vals$boundary))
    
    tryCatch({
       # Base Map
       m <- leaflet() %>%
            # Blank Layer (Default)
            addTiles(urlTemplate = "", attribution = "", group = "Blank") %>%
            addProviderTiles(providers$Esri.WorldImagery, group = "Satellite") %>%
            addProviderTiles(providers$Esri.WorldTopoMap, group = "Topographic") %>%
            addProviderTiles(providers$OpenStreetMap, group = "Street") %>%
            # Hybrid Layer (Satellite + Labels)
            addProviderTiles(providers$Esri.WorldImagery, group = "Hybrid") %>%
            addProviderTiles(providers$CartoDB.PositronOnlyLabels, group = "Hybrid")
       
       active_overlays <- c()

       # Layer 1 & 2: DEM Dependencies (Heatmap & Contours)
       if (!is.null(vals$dem)) {
           r <- vals$dem
           r_wgs <- terra::project(r, "EPSG:4326")
           r_layer <- raster::raster(r_wgs)
           
           # Heatmap
           if (isTRUE(input$show_heatmap)) {
               pal <- colorNumeric(viridis::viridis(100), values(r_layer), na.color = "transparent")
               m <- m %>% addRasterImage(r_layer, colors = pal, opacity = 0.7, group = "Elevation (Heatmap)", project = FALSE) %>%
                          addLegend(pal = pal, values = values(r_layer), title = "Elevation (m)")
               active_overlays <- c(active_overlays, "Elevation (Heatmap)")
           }
           
           # Contours
           if (!is.null(vals$contours)) {
               c_col <- input$contour_color
               c_col_hex <- switch(tolower(c_col), "black"="#000000", "white"="#ffffff", "red"="#ff0000", "#000000")
               
               sf_contours <- st_as_sf(vals$contours)
               sf_contours_wgs <- st_transform(sf_contours, 4326)
               
               if (nrow(sf_contours_wgs) > 0) {
                   m <- m %>% addPolylines(data = sf_contours_wgs, color = c_col_hex, weight = 1.5, opacity = 1.0, group = "Contours")
                   active_overlays <- c(active_overlays, "Contours")
               }
           }
       }
       
       # Layer 3: Boundary Polygons & Points
       if (!is.null(vals$boundary)) {
          log(paste("Rendering Boundary. Rows:", nrow(vals$boundary)))
          tryCatch({
             bound_wgs <- st_transform(vals$boundary, 4326)
             m <- m %>% addPolygons(data = bound_wgs, color = "blue", weight = 2, fillOpacity = 0.1, group = "Boundaries")
             active_overlays <- c(active_overlays, "Boundaries")
             
             # Render Individual Points if available
             if (!is.null(vals$boundary_points)) {
                 pts_wgs <- st_transform(vals$boundary_points, 4326)
                 m <- m %>% addCircleMarkers(data = pts_wgs, radius = 4, color = "red", fillOpacity = 0.8, group = "Points")
                 active_overlays <- c(active_overlays, "Points")
             }
             
             # If DEM is missing, center on Boundary
             if (is.null(vals$dem)) {
                 bbox <- st_bbox(bound_wgs)
                 m <- m %>% fitBounds(bbox[["xmin"]], bbox[["ymin"]], bbox[["xmax"]], bbox[["ymax"]])
             }
             
          }, error = function(e_bound) {
             log(paste("Boundary Rendering Error:", e_bound$message))
          })
       }
       
       # Add Layers Control LAST (Dynamic)
       all_bases <- c("Blank", "Satellite", "Hybrid", "Topographic", "Street")
       
       if(length(active_overlays) > 0) {
           m <- m %>% addLayersControl(baseGroups = all_bases,
                                       overlayGroups = active_overlays,
                                       options = layersControlOptions(collapsed = FALSE))
       } else {
           m <- m %>% addLayersControl(baseGroups = all_bases,
                                       overlayGroups = character(0), 
                                       options = layersControlOptions(collapsed = FALSE))
       }
       
       m
       
    }, error = function(e) {
       log(paste("Leaflet Error:", e$message))
       leaflet() %>% addTiles() %>% 
       addPopups(0, 0, paste("Error rendering map:", e$message))
    })
  })

  # 3D Rendering Logic (Interactive 3D)
  output$terrain3d <- renderRglwidget({
    req(vals$elmat)
    tryCatch({
      if (rgl.cur() > 0) rgl.close()
      open3d()
      bg3d("white")
      
      elmat <- vals$elmat
      res <- vals$res
      x_coords <- (1:ncol(elmat)) * res
      y_coords <- (1:nrow(elmat)) * res
      
      # Logic to handle dimensions
      # Create Color Palette based on Height (Z)
      z_vals <- if(length(x_coords) == nrow(elmat)) as.vector(elmat) else as.vector(t(elmat))
      
      # Handle NA for colors
      z_vals_clean <- z_vals
      z_vals_clean[is.na(z_vals_clean)] <- min(z_vals, na.rm=TRUE) 
      
      # Map Z to Colors
      n_cols <- 100
      pal <- viridis::viridis(n_cols)
      z_cuts <- cut(z_vals_clean, breaks = n_cols, labels = FALSE)
      col_vec <- pal[z_cuts]
      
      # Logic to handle dimensions
      if(length(x_coords) == nrow(elmat) && length(y_coords) == ncol(elmat)) {
         surface3d(x_coords, y_coords, elmat, color = col_vec, alpha=1.0, lit=TRUE)
      } else if (length(x_coords) == ncol(elmat) && length(y_coords) == nrow(elmat)) {
         surface3d(x_coords, y_coords, t(elmat), color = col_vec, alpha=1.0, lit=TRUE)
      } else {
         surface3d(1:nrow(elmat), 1:ncol(elmat), elmat, color = col_vec, alpha=1.0, lit=TRUE)
      }
      
      # Scale Bar Legend (using bgplot3d for static 2D overlay)
      bgplot3d({
         par(mar=c(0,0,0,0))
         plot.new()
         # Draw Gradient Legend
         legend_image <- as.raster(matrix(rev(pal), ncol=1))
         rasterImage(legend_image, 0.9, 0.1, 0.95, 0.7)
         # Draw Labels
         text(x=0.96, y = seq(0.1, 0.7, l=5), 
              labels = round(seq(min(elmat, na.rm=TRUE), max(elmat, na.rm=TRUE), l=5), 1), 
              adj=0, cex=0.8, font=2)
         text(x=0.92, y = 0.75, labels="Elev (m)", font=2, cex=0.9, adj=0.5)
      })
      
      axes3d()
      title3d(xlab = "Longitude (m)", ylab = "Latitude (m)", zlab = "Elevation (m)")
      aspect3d(1, 1, 0.2) 
      view3d(theta = 45, phi = 35, fov = 60, zoom = 0.75)
      rglwidget(width = 1200, height = 700)
      
    }, error = function(e) {
      log(paste("3D Render Error:", e$message))
      NULL
    })
  })
  
  # NEW: 3D Contour Map Output
  output$contour3d <- renderRglwidget({
    req(vals$elmat)
    tryCatch({
      if (rgl.cur() > 0) rgl.close()
      open3d()
      bg3d("white")
      elmat <- vals$elmat
      res <- vals$res
      x_coords <- (1:ncol(elmat)) * res
      y_coords <- (1:nrow(elmat)) * res
      
      title3d(xlab = "Longitude (m)", ylab = "Latitude (m)", zlab = "Elevation (m)")
      aspect3d(1, 1, 1) 
      
      # Transparent Surface
      if(length(x_coords) == nrow(elmat) && length(y_coords) == ncol(elmat)) {
         surface3d(x_coords, y_coords, elmat, color = "white", alpha=0.3, front="lines", back="lines") 
         surface3d(x_coords, y_coords, elmat, color = "green", alpha=0.1) 
      } else if (length(x_coords) == ncol(elmat) && length(y_coords) == nrow(elmat)) {
         elmat <- t(elmat)
         surface3d(x_coords, y_coords, elmat, color = "white", alpha=0.3, front="lines", back="lines")
         surface3d(x_coords, y_coords, elmat, color = "green", alpha=0.1) 
      } else {
         surface3d(1:nrow(elmat), 1:ncol(elmat), elmat, color = "white", alpha=0.1)
      }
      
      # 3D Contours (Safe Check)
      if (!is.null(vals$contours)) {
        c_data <- contourLines(x_coords, y_coords, elmat, nlevels = 20)
        if (length(c_data) > 0) {
            for (k in seq_along(c_data)) {
              z_vals <- rep(c_data[[k]]$level, length(c_data[[k]]$x))
              lines3d(c_data[[k]]$x, c_data[[k]]$y, z_vals, color = "black", lwd = 3)
            }
        }
      } else {
         log("Skipping 3D contours (none available).")
      }
      
      axes3d()
      box3d()
      view3d(theta = 45, phi = 35, fov = 60, zoom = 0.75)
      rglwidget(width = 1200, height = 700)
      
    }, error = function(e) {
      log(paste("3D Contour Render Error:", e$message))
      NULL
    })
  })

  # Dynamic Download Section Renderer
  output$dl_section <- renderUI({
    req(vals$mode)
    
    if (vals$mode == "terrain") {
       tagList(
         layout_columns(
            downloadButton("dem_dl", "DEM", class="btn-sm btn-outline-secondary w-100"),
            downloadButton("contour_dl", "Contour SHP", class="btn-sm btn-outline-secondary w-100")
         ),
         layout_columns(
            downloadButton("map_dl", "Map PNG", class="btn-sm btn-outline-secondary w-100"),
            downloadButton("unc_dl", "Uncertainty", class="btn-sm btn-outline-secondary w-100")
         ),
         layout_columns(
            downloadButton("gdb_dl", "Download GDB", class="btn-sm btn-outline-success w-100")
         )
       )
    } else if (vals$mode == "boundary") {
       tagList(
         h6("Polygon Downloads", class="text-muted mb-2"),
         layout_columns(
            downloadButton("map_dl", "Map of Polygons (PNG)", class="btn-sm btn-outline-secondary w-100"),
            downloadButton("bound_dl", "Boundary SHP", class="btn-sm btn-outline-secondary w-100")
         ),
         layout_columns(
            downloadButton("gdb_dl", "Download GDB", class="btn-sm btn-outline-success w-100")
         )
       )
    } else {
       div(class="text-muted small text-center", "Select an operation to see downloads.")
    }
  })

  # Downloads (Safe Logic)
  output$dem_dl <- downloadHandler(
    filename = "DEM.tif",
    content = function(file) {
      validate(need(vals$out_dir, "Please 'Show Terrain' first to generate DEM."))
      req(vals$out_dir)
      file.copy(file.path(vals$out_dir, "DEM.tif"), file)
    }
  )

  output$contour_dl <- downloadHandler(
    filename = "Contours.zip", 
    content = function(file) {
      validate(need(vals$out_dir, "Please 'Show Terrain' first to generate Contours."))
      req(vals$out_dir)
      
      tryCatch({
          # Check if contours exist
          files <- list.files(vals$out_dir, pattern = "contours", full.names = TRUE)
          log(paste("Downloading contours. Found:", length(files), "files."))
          
          if (length(files) > 0) {
            # Use zip::zipr with explicit checks
            zip::zipr(file, files)
          } else {
            showNotification("No contour files generated to download.", type = "error")
          }
      }, error = function(e) {
         log(paste("Download Error:", e$message))
         showNotification(paste("Download failed:", e$message), type = "error")
      })
    }
  )
  
  output$map_dl <- downloadHandler(
    filename = "Topographic_Map.png", 
    content = function(file) {
      req(visual_plot())
      tmp_png <- file.path(tempdir(), "map_output.png")
      tryCatch({
          ggsave(tmp_png, plot = visual_plot(), width = 10, height = 8, dpi = 300)
          file.copy(tmp_png, file)
      }, error = function(e) {
          log(paste("Error saving PNG:", e$message))
      })
    }
  )

  output$unc_dl <- downloadHandler(
    filename = "Uncertainty.tif", 
    content = function(file) {
      validate(need(vals$out_dir, "Please 'Show Terrain' first to generate Uncertainty map."))
      req(vals$out_dir)
      file.copy(file.path(vals$out_dir, "kriging_uncertainty.tif"), file)
    }
  )

  # NEW: Boundary Shapefile Download
  output$bound_dl <- downloadHandler(
    filename = "Boundaries.zip",
    content = function(file) {
      validate(need(vals$boundary, "Please upload a Boundary file and click 'Show Boundary' first."))
      req(vals$boundary)
      tmp_dir <- file.path(tempdir(), "boundary_shp")
      dir.create(tmp_dir, showWarnings = FALSE)
      
      # Write Shapefile to Temp Folder
      st_write(vals$boundary, file.path(tmp_dir, "boundary.shp"), delete_layer = TRUE)
      
      # Zip
      files <- list.files(tmp_dir, full.names = TRUE)
      zip::zipr(file, files)
    }
  )
  
  # NEW: GDB Download (Vectors Only)
  output$gdb_dl <- downloadHandler(
    filename = "Project_GDB.zip",
    content = function(file) {
       req(!is.null(vals$contours) || !is.null(vals$boundary))
       
       # Create a UNIQUE timestamped directory to avoid file locking collisions
       # structure: temp/unique_id/Project_Dataset.gdb
       unique_id <- format(Sys.time(), "%H%M%S_%OS3")
       tmp_base <- file.path(tempdir(), paste0("gdb_run_", unique_id))
       dir.create(tmp_base, showWarnings = FALSE)
       
       tmp_gdb <- file.path(tmp_base, "Project_Dataset.gdb")
       
       # Write Layers
       tryCatch({
          # 1. Contours
          if(!is.null(vals$contours)) {
              st_write(st_as_sf(vals$contours), dsn = tmp_gdb, layer = "Contours", append = FALSE)
          }
          # 2. Boundaries
          if(!is.null(vals$boundary)) {
              b_valid <- st_make_valid(vals$boundary)
              st_write(b_valid, dsn = tmp_gdb, layer = "Boundary", append = FALSE)
          }
          # 3. Points
          if(!is.null(vals$boundary_points)) {
             st_write(vals$boundary_points, dsn = tmp_gdb, layer = "Ref_Points", append = FALSE)
          }
          log("GDB write successful")
          
       }, error = function(e) {
          log(paste("GDB Failed:", e$message))
          showNotification("GDB Driver not found. Falling back to Shapefiles...", type = "warning", duration = 10)
          
          # FALLBACK: Write Shapefiles
          unlink(tmp_gdb, recursive = TRUE)
          fallback_dir <- file.path(tempdir(), "Project_Layers_SHP")
          if(dir.exists(fallback_dir)) unlink(fallback_dir, recursive=TRUE)
          dir.create(fallback_dir)
          
          if(!is.null(vals$contours)) st_write(st_as_sf(vals$contours), file.path(fallback_dir, "Contours.shp"), delete_layer=TRUE)
          if(!is.null(vals$boundary)) st_write(st_make_valid(vals$boundary), file.path(fallback_dir, "Boundary.shp"), delete_layer=TRUE)
          if(!is.null(vals$boundary_points)) st_write(vals$boundary_points, file.path(fallback_dir, "Points.shp"), delete_layer=TRUE)
          
          # Point tmp_gdb to this new dir for zipping
          assign("tmp_gdb", fallback_dir, inherits = TRUE)
       })
       
       # ZIP
       curr_wd <- getwd()
       if(exists("tmp_gdb") && dir.exists(tmp_gdb)) {
           setwd(dirname(tmp_gdb))
           zip::zip("output.zip", files = basename(tmp_gdb))
           file.copy("output.zip", file)
       } else {
           stop("Output directory generation failed completely.")
       }
       setwd(curr_wd)
    }
  )

  output$log <- renderText(log())
}

shinyApp(ui, server)
