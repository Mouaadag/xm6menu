// Swift cannot import macros that are built from other macros. The two
// constants below are such macros in mdr-c/Headphones.h, so they are
// re-exported here as typed constants under their original names. Their
// values are still computed from the library's own definitions.
#pragma once
#include "mdr-c/Headphones.h"

enum {
    CMDR_INIT_DEFAULT_VALUE = MDR_HEADPHONES_INIT_DEFAULT,
    CMDR_SYNC_DEFAULT_VALUE = MDR_HEADPHONES_SYNC_DEFAULT,
};

#undef MDR_HEADPHONES_INIT_DEFAULT
static const MDRHeadphonesInitFlags MDR_HEADPHONES_INIT_DEFAULT = CMDR_INIT_DEFAULT_VALUE;

#undef MDR_HEADPHONES_SYNC_DEFAULT
static const MDRHeadphonesSyncFlags MDR_HEADPHONES_SYNC_DEFAULT = CMDR_SYNC_DEFAULT_VALUE;
