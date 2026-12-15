################################################################################
#
# python-keycard-py
#
################################################################################

PYTHON_KEYCARD_PY_VERSION = 0.8.0
PYTHON_KEYCARD_PY_SOURCE = keycard-$(PYTHON_KEYCARD_PY_VERSION).tar.gz
PYTHON_KEYCARD_PY_SITE = https://files.pythonhosted.org/packages/ac/6c/ab1bd2f6f129915883aed17b46aea62d3466bf0e3ee220b3cfa3bba06e87
PYTHON_KEYCARD_PY_SETUP_TYPE = flit
PYTHON_KEYCARD_PY_LICENSE = MIT

$(eval $(python-package))
