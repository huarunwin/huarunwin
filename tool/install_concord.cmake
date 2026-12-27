# The Flutter setup hook publishes one immutable set per target during assembly.
# Read the pointer at install time, after the hook has run.
set(proxy_artifacts "${CMAKE_CURRENT_SOURCE_DIR}/../third_party/FlClash/libclash/embedded-${FLUTTER_TARGET_PLATFORM}")
install(CODE "
  set(proxy_artifacts \"${proxy_artifacts}\")
  set(proxy_destination \"${CMAKE_INSTALL_PREFIX}\")
  include(\"${CMAKE_CURRENT_LIST_DIR}/install_concord_set.cmake\")
" COMPONENT Runtime)
