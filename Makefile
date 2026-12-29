.PHONY: all clean dotfiles install install-arkime install-remnux lint test unit-test update update-arkime update-remnux

DOTFILES := .bashrc .vimrc

all:
	@echo "Select one of the targets clean, dotfiles, install, install-arkime, test, update or update-arkime."

clean:
	./bin/clean.sh

dotfiles:
	for file in $(DOTFILES); do install -m 600 "$$file" "$$HOME/$$file"; done
	mkdir -p "$$HOME/.vim/.undo"

install: install-remnux

install-arkime:
	./bin/setup-arkime.sh

install-remnux:
	./bin/setup-remnux.sh

test: lint unit-test

unit-test:
	bats tests

lint:
	shellcheck bin/*.sh files/*.sh tests/*.bats tests/*.sh .github/scripts/*.sh .bashrc .remnux_aliases .arkime_aliases

update: update-remnux

update-arkime:
	git pull
	./bin/update-arkime.sh

update-remnux:
	git pull
	./bin/update-remnux.sh
