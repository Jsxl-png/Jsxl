// Pgg — pure value validation shared by Settings and SpringBoard; no I/O.
#ifndef PGT_MEDIA_RULES_H
#define PGT_MEDIA_RULES_H
#include <stdbool.h>
#include <stdint.h>
#include <stddef.h>
#include <string.h>
// Actual compressed input bytes; decode limits remain independent below.
static const uint64_t PGTMediaByteLimit = UINT64_C(30) * 1024 * 1024;
static inline bool PGTMediaByteCountValid(uint64_t bytes) {
    return bytes > 0 && bytes <= PGTMediaByteLimit;
}
static inline int PGTHexDigit(unsigned char c) {
    if (c >= '0' && c <= '9') return c - '0';
    if (c >= 'a' && c <= 'f') return c - 'a' + 10;
    if (c >= 'A' && c <= 'F') return c - 'A' + 10;
    return -1;
}
static inline bool PGTHexColorRGB(const char *text, uint32_t *rgb) {
    if (!text || strlen(text) != 7 || text[0] != '#') return false;
    uint32_t result = 0;
    for (size_t i = 1; i < 7; i++) {
        int digit = PGTHexDigit((unsigned char)text[i]);
        if (digit < 0) return false;
        result = (result << 4) | (unsigned)digit;
    }
    if (rgb) *rgb = result;
    return true;
}
static inline bool PGTMediaNameValid(const char *text) {
    if (!text || strlen(text) != 40 || (strcmp(text + 36, ".gif") && strcmp(text + 36, ".png"))) return false;
    for (size_t i = 0; i < 36; i++) {
        if (i == 8 || i == 13 || i == 18 || i == 23) { if (text[i] != '-') return false; }
        else if (PGTHexDigit((unsigned char)text[i]) < 0) return false;
    }
    return true;
}
static inline bool PGTMaterialExtentValid(uint64_t width, uint64_t height, uint64_t count, bool animated) {
    return width > 0 && height > 0 && width <= 512 && height <= 512 && count > 0 && count <= (animated ? 120u : 1u) && width * height * count <= 12000000u;
}
#endif
