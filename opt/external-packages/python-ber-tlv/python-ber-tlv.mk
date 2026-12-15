################################################################################
#
# python-ber-tlv
#
################################################################################

PYTHON_BER_TLV_VERSION = 0.0.6
PYTHON_BER_TLV_SOURCE = ber-tlv-$(PYTHON_BER_TLV_VERSION).tar.gz
PYTHON_BER_TLV_SITE = https://files.pythonhosted.org/packages/ae/d9/0a20d07636ff53b3045e855a1c68f4dbae84cfbaed32b9877087a4b12f99
PYTHON_BER_TLV_SETUP_TYPE = setuptools
PYTHON_BER_TLV_LICENSE = MIT
PYTHON_BER_TLV_LICENSE_FILES = LICENSE

$(eval $(python-package))
