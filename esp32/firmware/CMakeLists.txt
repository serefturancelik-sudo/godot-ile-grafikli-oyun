cmake_minimum_required(VERSION 3.22)
set(COMPONENTS main)
include($ENV{IDF_PATH}/tools/cmake/project.cmake)
project(nukleer_savasi)
# Resimler kendi bölümüne yazılır
esptool_py_flash_to_partition(flash "veri" "${CMAKE_SOURCE_DIR}/veri.bin")
