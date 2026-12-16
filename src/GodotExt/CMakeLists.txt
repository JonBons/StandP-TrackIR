add_library(sptrackir SHARED
    register_types.cpp
    trackir_node.cpp
    trackir_node.h
)
target_link_libraries(sptrackir PRIVATE godot-cpp.template_release trackir_core)
set_target_properties(sptrackir PROPERTIES
    OUTPUT_NAME "sptrackir"
    RUNTIME_OUTPUT_DIRECTORY "${CMAKE_SOURCE_DIR}/dist/StandPTrackIR"
    RUNTIME_OUTPUT_DIRECTORY_RELEASE "${CMAKE_SOURCE_DIR}/dist/StandPTrackIR"
    RUNTIME_OUTPUT_DIRECTORY_DEBUG "${CMAKE_SOURCE_DIR}/dist/StandPTrackIR"
)
