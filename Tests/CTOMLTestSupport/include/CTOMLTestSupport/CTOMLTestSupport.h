#ifndef CTOML_TEST_SUPPORT_H
#define CTOML_TEST_SUPPORT_H

#include <stdint.h>

/// The number of nodes CTOML has allocated for TOMLKit and not yet deleted.
int64_t ctomlTestLiveNodeCount(void);

#endif /* CTOML_TEST_SUPPORT_H */
