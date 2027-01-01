# SPDX-FileCopyrightText: None
# SPDX-License-Identifier: MIT

if (NOT CPACK_GENERATOR MATCHES "^NSIS(64)?$")
    return()
endif()

if (CMAKE_VERSION VERSION_LESS "3.19")
    message(FATAL_ERROR "The NSIS installer requires CPack 3.19 or newer.")
endif()

# Deploy into CPack's fresh install tree, independent of install-msvc.
list(APPEND CPACK_PRE_BUILD_SCRIPTS "${CMAKE_CURRENT_LIST_DIR}/Deploy.cmake")
set(CPACK_RESOURCE_FILE_LICENSE "${CMAKE_CURRENT_LIST_DIR}/../../LICENSE")
set(CPACK_NSIS_ENABLE_UNINSTALL_BEFORE_INSTALL ON)
set(CPACK_PACKAGE_INSTALL_DIRECTORY "Pineapple Pictures")
set(CPACK_PACKAGE_INSTALL_REGISTRY_KEY "Pineapple Pictures")
set(CPACK_PACKAGE_EXECUTABLES "ppic" "Pineapple Pictures")
set(CPACK_NSIS_DISPLAY_NAME "Pineapple Pictures")
set(CPACK_NSIS_PACKAGE_NAME "Pineapple Pictures")
set(CPACK_NSIS_INSTALLED_ICON_NAME [[bin\ppic.exe]])
set(CPACK_NSIS_MUI_ICON "${CMAKE_CURRENT_LIST_DIR}/../../assets/icons/app-icon.ico")
