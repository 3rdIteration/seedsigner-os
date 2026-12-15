################################################################################
#
# python-keycard-py
#
################################################################################

PYTHON_KEYCARD_PY_VERSION = 0.7.0
PYTHON_KEYCARD_PY_SOURCE = keycard-$(PYTHON_KEYCARD_PY_VERSION).tar.gz
PYTHON_KEYCARD_PY_SITE = https://files.pythonhosted.org/packages/73/2b/17218ff2d9b91d5d291288cdd66ef89055c7780f7a330b58d60b2dd339aa
PYTHON_KEYCARD_PY_SETUP_TYPE = flit
PYTHON_KEYCARD_PY_LICENSE = MIT

$(eval $(python-package))
