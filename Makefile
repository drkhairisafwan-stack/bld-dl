.PHONY: build test smoke bench
build: ; blood build -o bdl
test:  ; blood check && blood lint && blood test
smoke: build ; ./smoke.sh ./bdl
bench: build ; ./bench.sh 3
