# Dotfiles

This release of my [dotfiles](https://github.com/redjax/dotfiles) includes a [chezmoi](https://www.chezmoi.io) binary for your platform and the Chezmoi template files used to render dotfiles in your `$HOME` directory.

The dotfiles are distributed this way because rendering them substitutes values derived from the host they're rendered on, i.e. your `$HOME` path, the `$USER` running them, and a Git identity. This release method has been in use since [`v0.2.0`](https://github.com/redjax/dotfiles/releases/tag/v0.2.0).

## Version

{{VERSION}}

## Install

The `./install.sh` script copies `source/` to `~/.local/share/chezmoi`, runs `chezmoi init` (you will be asked whether or not you want to configure git), then runs `chezmoi apply`.

## Examples

Preview the changes without writing anything:

```shell
./install.sh --dry-run
```

Replace an existing chezmoi source directory (the old one is moved aside to `<dir>.bak.<timestamp>`):

```shell
./install.sh --replace
```

Also install the bundled `chezmoi` to `~/.local/bin`:

```shell
./install.sh --install-bin
```

See all options:

```shell
./install.sh --help
```
