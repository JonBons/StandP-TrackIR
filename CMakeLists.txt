cmake_minimum_required(VERSION 3.20)
project(StandPTrackIR LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
# Static CRT so the DLL has no Visual C++ redistributable dependency
set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded" CACHE STRING "" FORCE)

# godot-cpp (4.4 API, loads fine in newer engines such as 4.8)
add_subdirectory(third_party/godot-cpp)
# Portable tracking library copied from RON-TrackIR
add_subdirectory(src/TrackingCore)
add_subdirectory(src/GodotExt)
