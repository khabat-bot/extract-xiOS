#ifndef XIOS_BRIDGE_H
#define XIOS_BRIDGE_H

#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

/*
 * Build an XISO image from an input directory.
 * Returns 0 on success. On failure, error_buffer holds a message.
 */
int xios_create_iso(const char *input_dir,
                    const char *output_dir,
                    const char *iso_name,
                    char *error_buffer,
                    size_t error_buffer_size);

/*
 * Extract a supported Xbox ISO image into output_dir.
 * Returns 0 on success. On failure, error_buffer holds a message.
 */
int xios_extract_iso(const char *input_iso,
                     const char *output_dir,
                     char *error_buffer,
                     size_t error_buffer_size);

#ifdef __cplusplus
}
#endif

#endif
