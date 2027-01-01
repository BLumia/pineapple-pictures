# SPDX-FileCopyrightText: None
# SPDX-License-Identifier: MIT

if (NOT CPACK_GENERATOR MATCHES "^NSIS(64)?$")
    return()
endif()

# build.ps1 -Deploy adds the runtime DLLs and plugins after cmake --install.
# Use that whole directory instead of re-running the install rules.
foreach (file IN ITEMS ppic.exe Qt6Core.dll Qt6Gui.dll Qt6Widgets.dll Qt6Svg.dll
                       Qt6SvgWidgets.dll platforms/qwindows.dll LICENSE)
    if (NOT EXISTS "${CPACK_PPIC_DEPLOY_DIR}/${file}" OR IS_DIRECTORY "${CPACK_PPIC_DEPLOY_DIR}/${file}")
        message(FATAL_ERROR "Missing ${CPACK_PPIC_DEPLOY_DIR}/${file}. Run build.ps1 -Deploy before packaging.")
    endif()
endforeach()
if (EXISTS "${CPACK_PPIC_DEPLOY_DIR}/data")
    message(FATAL_ERROR "Use a clean deployment directory without portable user data.")
endif()

unset(CPACK_INSTALL_CMAKE_PROJECTS)
set(CPACK_INSTALLED_DIRECTORIES "${CPACK_PPIC_DEPLOY_DIR}" "/bin")
set(CPACK_RESOURCE_FILE_LICENSE "${CPACK_PPIC_DEPLOY_DIR}/LICENSE")

set(CPACK_PACKAGE_INSTALL_DIRECTORY "Pineapple Pictures")
set(CPACK_PACKAGE_INSTALL_REGISTRY_KEY "Pineapple Pictures")
set(CPACK_PACKAGE_EXECUTABLES "ppic" "Pineapple Pictures")
set(CPACK_NSIS_DISPLAY_NAME "Pineapple Pictures")
set(CPACK_NSIS_PACKAGE_NAME "Pineapple Pictures")
set(CPACK_NSIS_INSTALLED_ICON_NAME [[bin\ppic.exe]])
set(CPACK_NSIS_MUI_ICON "${CMAKE_CURRENT_LIST_DIR}/../../assets/icons/app-icon.ico")
