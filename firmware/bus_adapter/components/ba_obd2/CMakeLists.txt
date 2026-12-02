idf_component_register(SRCS "ba_obd2.c" INCLUDE_DIRS "include" REQUIRES ba_vehicle)
target_compile_options(${COMPONENT_LIB} PRIVATE -Wall -Wextra -Werror)
