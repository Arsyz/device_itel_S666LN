#!/bin/bash

# lineage-24.0-beta: this file is sourced by build/envsetup.sh.
# The old body cloned every dependency again with hard-coded branches
# (sixteen / seventeen / lineage-24.0), which overwrites or conflicts with the
# repos placed by .repo/local_manifests/rs4.xml. On the beta branch all trees
# come from the manifest, so keep this file as a no-op.
#
# The two patches formerly applied here (WPA3 and fenrir compatibility) are
# recorded in bringup-6.12/manifest/README.md and must be applied explicitly
# after repo sync if still needed for LOS 24.0.

: # intentional no-op
