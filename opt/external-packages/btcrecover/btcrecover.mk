################################################################################
#
# btcrecover
#
# Only what `seedrecover.py --wallet-type bip39` needs (~2.6MB instead of
# ~43MB): the btcrecover package without its test suite and OpenCL kernels,
# the bundled pure-Python helpers in lib/ that its modules import at load
# time, the BIP39 wordlists and the BTC derivation path list.
#
# BTCRecover imports its bundled helpers as top-level `lib.*` and opens
# derivationpath-lists/ relative to the working directory, so it is installed
# as a directory tree rather than into site-packages.
#
################################################################################

BTCRECOVER_VERSION = 30fb4a1cc284f8e13e26937c62f4c5deaa5273c5
BTCRECOVER_SITE = $(call github,3rdIteration,btcrecover,$(BTCRECOVER_VERSION))
BTCRECOVER_LICENSE = GPL-2.0+
BTCRECOVER_LICENSE_FILES = LICENSE.txt
BTCRECOVER_DEPENDENCIES = python3

BTCRECOVER_INSTALL_DIR = $(TARGET_DIR)/opt/btcrecover

# lib/ modules seedrecover's BIP39 path never imports (checked by running the
# BIP39 recovery against a tree with each one removed).
BTCRECOVER_UNUSED_LIB = \
	block_io ccl_chrome_indexeddb emip3 opencl_brute passlib pyaes pylibscrypt

define BTCRECOVER_INSTALL_TARGET_CMDS
	rm -rf $(BTCRECOVER_INSTALL_DIR)
	mkdir -p $(BTCRECOVER_INSTALL_DIR)/derivationpath-lists
	cp -a $(@D)/btcrecover $(@D)/lib $(@D)/LICENSE.txt $(BTCRECOVER_INSTALL_DIR)/
	$(INSTALL) -m 0644 $(@D)/derivationpath-lists/BTC.txt \
		$(BTCRECOVER_INSTALL_DIR)/derivationpath-lists/BTC.txt
	rm -rf $(BTCRECOVER_INSTALL_DIR)/btcrecover/test \
		$(BTCRECOVER_INSTALL_DIR)/btcrecover/opencl
	for m in $(BTCRECOVER_UNUSED_LIB); do rm -rf $(BTCRECOVER_INSTALL_DIR)/lib/$$m; done
	find $(BTCRECOVER_INSTALL_DIR)/btcrecover/wordlists -type f ! -name 'bip39-*.txt' -delete
	find $(BTCRECOVER_INSTALL_DIR) -name __pycache__ -prune -exec rm -rf {} +
endef

$(eval $(generic-package))
