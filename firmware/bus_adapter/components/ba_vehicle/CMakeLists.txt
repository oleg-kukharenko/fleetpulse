idf_component_register(SRCS "ba_vehicle.c"
                       INCLUDE_DIRS "include"
                       REQUIRES fp_proto)
target_compile_options(${COMPONENT_LIB} PRIVATE -Wall -Wextra -Werror)
