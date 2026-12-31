.PHONY: build test smoke bench
build: ; blood build -o bld-dl
test:  ; blood check && blood lint && blood test
smoke: build ; ./smoke.sh ./bld-dl
bench: build ; ./bench.sh 3
