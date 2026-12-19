add_library(tabletka_source_layout INTERFACE)
target_include_directories(tabletka_source_layout INTERFACE
    "${PROJECT_SOURCE_DIR}/src/core"
    "${PROJECT_SOURCE_DIR}/src/services"
    "${PROJECT_SOURCE_DIR}/src/platform/linux"
    "${PROJECT_SOURCE_DIR}/src/hardware"
)
