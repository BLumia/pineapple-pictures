# SPDX-FileCopyrightText: None
# SPDX-License-Identifier: MIT

set(bin_dir "${CPACK_TEMPORARY_DIRECTORY}/bin")
if (NOT IS_ABSOLUTE "${CPACK_TEMPORARY_DIRECTORY}" OR NOT EXISTS "${bin_dir}/ppic.exe")
    message(FATAL_ERROR "Expected ppic.exe in CPack's staging directory.")
endif()

find_program(PWSH_EXECUTABLE pwsh REQUIRED)
execute_process(
    COMMAND "${PWSH_EXECUTABLE}" -NoProfile -NonInteractive -File
            "${CMAKE_CURRENT_LIST_DIR}/../../.github/scripts/build.ps1"
            -Deploy -DeployPrefix "${CPACK_TEMPORARY_DIRECTORY}"
    RESULT_VARIABLE deploy_result
)
if (NOT deploy_result STREQUAL "0")
    message(FATAL_ERROR "Windows deployment failed: ${deploy_result}")
endif()

foreach (file IN ITEMS ppic.exe passoc.exe default-assoc.pacfg LICENSE
                       Qt6Core.dll Qt6Gui.dll Qt6Widgets.dll Qt6Svg.dll
                       Qt6SvgWidgets.dll platforms/qwindows.dll)
    if (NOT EXISTS "${bin_dir}/${file}" OR IS_DIRECTORY "${bin_dir}/${file}")
        message(FATAL_ERROR "Missing ${file} in the Windows deployment.")
    endif()
endforeach()
if (EXISTS "${bin_dir}/data")
    message(FATAL_ERROR "Refusing to package portable user data.")
endif()
