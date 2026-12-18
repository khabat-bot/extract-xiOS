/*
 * xiso_bridge.c
 *
 * Small iOS-friendly entry points around extract-xiso.c.
 * The upstream engine is included directly so it can be reused without
 * spawning a process or letting CLI argument errors terminate the app.
 */

#include <stdarg.h>
#include <stddef.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static char g_xios_error[4096];
static size_t g_xios_error_length = 0;

/* Called by log_err() when XISO_IOS is defined. */
static void xios_record_error(const char *message) {
    size_t length;

    if (!message) return;

    length = strlen(message);
    if (g_xios_error_length >= sizeof(g_xios_error) - 1) return;

    if (length > sizeof(g_xios_error) - 1 - g_xios_error_length) {
        length = sizeof(g_xios_error) - 1 - g_xios_error_length;
    }
    if (length == 0) return;

    memcpy(g_xios_error + g_xios_error_length, message, length);
    g_xios_error_length += length;
    g_xios_error[g_xios_error_length] = '\0';
}

#define main extract_xiso_cli_main
#include "../extract-xiso.c"
#undef main

static void xios_begin_call(char *error_buffer, size_t error_buffer_size) {
    g_xios_error[0] = '\0';
    g_xios_error_length = 0;

    if (error_buffer && error_buffer_size > 0) {
        error_buffer[0] = '\0';
    }
}

static void xios_set_output_error(char *error_buffer,
                                  size_t error_buffer_size,
                                  const char *fallback) {
    if (!error_buffer || error_buffer_size == 0) return;

    error_buffer[0] = '\0';
    if (g_xios_error_length > 0) {
        snprintf(error_buffer, error_buffer_size, "%s", g_xios_error);
    } else {
        snprintf(error_buffer, error_buffer_size, "%s", fallback);
    }
}

static char *xios_copy_string(const char *value) {
    const char *source = value ? value : "";
    size_t length = strlen(source) + 1;
    char *copy = (char *)malloc(length);

    if (copy) {
        memcpy(copy, source, length);
    }
    return copy;
}

static int xios_iso_is_optimized(const char *path) {
    char tag[XISO_OPTIMIZED_TAG_LENGTH];
    int fd;
    int optimized = 0;

    fd = open(path, READFLAGS, 0);
    if (fd == -1) return 0;

    if (lseek(fd, (xoff_t)XISO_OPTIMIZED_TAG_OFFSET, SEEK_SET) != (xoff_t)-1 &&
        read(fd, tag, XISO_OPTIMIZED_TAG_LENGTH) == XISO_OPTIMIZED_TAG_LENGTH &&
        strncmp(tag, XISO_OPTIMIZED_TAG, XISO_OPTIMIZED_TAG_LENGTH_MIN) == 0) {
        optimized = 1;
    }

    close(fd);
    return optimized;
}

static void xios_restore_cwd(char *saved_cwd) {
    if (saved_cwd) {
        (void)chdir(saved_cwd);
        free(saved_cwd);
    }
}

static void xios_reset_common_state(void) {
    s_quiet = true;
    s_real_quiet = false;
    s_remove_systemupdate = false;
    s_xbox_disc_lseek = 0;
    s_total_bytes = 0;
    s_total_files = 0;
    s_total_bytes_all_isos = 0;
    s_total_files_all_isos = 0;

    if (s_copy_buffer) {
        free(s_copy_buffer);
        s_copy_buffer = NULL;
    }
}

int xios_create_iso(const char *input_dir,
                    const char *output_dir,
                    const char *iso_name,
                    char *error_buffer,
                    size_t error_buffer_size) {
    int err = 0;
    char *input_copy = NULL;
    char *output_copy = NULL;
    char *name_copy = NULL;
    char *saved_cwd = NULL;

    xios_begin_call(error_buffer, error_buffer_size);

    if (!input_dir || !output_dir || !iso_name) {
        xios_record_error("missing conversion arguments\n");
        xios_set_output_error(error_buffer, error_buffer_size, "Could not build the ISO.");
        return 1;
    }

    input_copy = xios_copy_string(input_dir);
    output_copy = xios_copy_string(output_dir);
    name_copy = xios_copy_string(iso_name);
    if (!input_copy || !output_copy || !name_copy) {
        xios_record_error("out of memory\n");
        err = 1;
    }

    if (!err) {
        saved_cwd = getcwd(NULL, 0);
        xios_reset_common_state();
        s_media_enable = true;

        err = boyer_moore_init(XISO_MEDIA_ENABLE, XISO_MEDIA_ENABLE_LENGTH, k_default_alphabet_size);
        if (!err) {
            err = create_xiso(input_copy, output_copy, nil, -1, nil,
                              name_copy, nil);
        }
        boyer_moore_done();

        xios_restore_cwd(saved_cwd);
    }

    free(input_copy);
    free(output_copy);
    free(name_copy);

    if (err) {
        xios_set_output_error(error_buffer, error_buffer_size, "Could not build the ISO.");
    }
    return err;
}

int xios_extract_iso(const char *input_iso,
                     const char *output_dir,
                     char *error_buffer,
                     size_t error_buffer_size) {
    int err = 0;
    char *input_copy = NULL;
    char *output_copy = NULL;
    char *saved_cwd = NULL;

    xios_begin_call(error_buffer, error_buffer_size);

    if (!input_iso || !output_dir) {
        xios_record_error("missing conversion arguments\n");
        xios_set_output_error(error_buffer, error_buffer_size, "Could not extract the ISO.");
        return 1;
    }

    input_copy = xios_copy_string(input_iso);
    output_copy = xios_copy_string(output_dir);
    if (!input_copy || !output_copy) {
        xios_record_error("out of memory\n");
        err = 1;
    }

    if (!err) {
        saved_cwd = getcwd(NULL, 0);
        xios_reset_common_state();

        s_copy_buffer = (char *)malloc(READWRITE_BUFFER_SIZE);
        if (!s_copy_buffer) {
            xios_record_error("out of memory\n");
            err = 1;
        } else {
            int optimized = xios_iso_is_optimized(input_copy);

            err = decode_xiso(input_copy, output_copy, k_extract, nil, !optimized);
            if (err == err_iso_no_files) {
                err = 0;
            }
        }

        if (s_copy_buffer) {
            free(s_copy_buffer);
            s_copy_buffer = NULL;
        }
        xios_restore_cwd(saved_cwd);
    }

    free(input_copy);
    free(output_copy);

    if (err) {
        xios_set_output_error(error_buffer, error_buffer_size, "Could not extract the ISO.");
    }
    return err;
}
