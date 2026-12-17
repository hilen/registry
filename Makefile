HILEN = ../hilen
HL = $(HILEN)/target/self-host/hl
FLAGS = -I$(abspath $(HILEN)/libraries/db/native) -I$(abspath $(HILEN)/libraries/tls/native) -I$(abspath $(HILEN)/libraries/crypto/native) -L$(abspath $(HILEN)/target/native)

build:
	$(HL) $(FLAGS) .

deps:
	$(MAKE) -C $(HILEN) standalone sqlite tls crypto
