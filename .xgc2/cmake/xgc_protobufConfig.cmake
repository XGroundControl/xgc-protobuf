get_filename_component(
  XGC_PROTOBUF_PREFIX
  "${CMAKE_CURRENT_LIST_DIR}/../../.."
  ABSOLUTE
)

set(XGC_PROTOBUF_SCHEMA_ROOT "${XGC_PROTOBUF_PREFIX}/share/xgc-protobuf")
set(XGC_PROTOBUF_PROTO_ROOT "${XGC_PROTOBUF_SCHEMA_ROOT}/proto")
set(XGC_PROTOBUF_DESCRIPTOR_SET
    "${XGC_PROTOBUF_SCHEMA_ROOT}/descriptors/xgc-protocols.pb")
set(XGC_PROTOBUF_REGISTRY_JSON "${XGC_PROTOBUF_SCHEMA_ROOT}/registry/registry.json")
set(XGC_PROTOBUF_REGISTRY_YAML "${XGC_PROTOBUF_SCHEMA_ROOT}/registry/messages.yaml")

foreach(_xgc_protobuf_path IN ITEMS
    "${XGC_PROTOBUF_PROTO_ROOT}"
    "${XGC_PROTOBUF_DESCRIPTOR_SET}"
    "${XGC_PROTOBUF_REGISTRY_JSON}"
    "${XGC_PROTOBUF_REGISTRY_YAML}")
  if(NOT EXISTS "${_xgc_protobuf_path}")
    set(xgc_protobuf_FOUND FALSE)
    set(xgc_protobuf_NOT_FOUND_MESSAGE
        "xgc-protobuf installation is incomplete: ${_xgc_protobuf_path} is missing")
    return()
  endif()
endforeach()

if(NOT TARGET xgc_protobuf::schemas)
  add_library(xgc_protobuf::schemas INTERFACE IMPORTED)
endif()

set(xgc_protobuf_FOUND TRUE)
unset(_xgc_protobuf_path)
