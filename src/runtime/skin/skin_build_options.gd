## Opzioni di compilazione di una skin in pagine atlas. Fanno parte della validità della cache:
## se cambiano (es. l'utente attiva "Alta fedeltà"), la skin viene ricompilata.
class_name SkinBuildOptions
extends RefCounted

enum Compression {
	AUTO,  ## PC: nessuna; mobile: ASTC 4×4 se la GPU lo supporta, altrimenti ETC2
	NONE,  ## RGBA8 senza perdita
	ETC2,
	ASTC,
}

var compression: int = Compression.AUTO
## "Alta fedeltà": forza la compressione NONE anche su mobile.
var high_fidelity: bool = false
var mipmaps: bool = true
## Lato delle pagine atlas (2048 è sicuro su tutte le GPU mobili).
var page_size: int = 2048
## Pixel di bordo ripetuti attorno a ogni immagine nell'atlas.
var extrude: int = 2
## Altezza massima di code/corpi LN dopo il taglio Percy.
var max_ln_height: int = 2048
## Lato massimo di una texture dedicata (immagini che non entrano in una pagina).
var max_texture_size: int = 4096
## Tetto di memoria video per una skin: oltre, le immagini @2x vengono dimezzate.
var vram_budget_mb: float = 256.0
## Decodifica e costruzione delle pagine in parallelo su WorkerThreadPool.
var parallel: bool = true


## Opzioni consigliate per la piattaforma corrente.
static func for_platform() -> SkinBuildOptions:
	var o := SkinBuildOptions.new()
	if OS.has_feature("mobile"):
		o.vram_budget_mb = 48.0
	return o


## Compressione effettiva (AUTO risolta in base alla piattaforma).
func resolved_compression() -> int:
	if high_fidelity:
		return Compression.NONE
	if compression != Compression.AUTO:
		return compression
	if OS.has_feature("mobile"):
		return Compression.ASTC if OS.has_feature("astc") else Compression.ETC2
	return Compression.NONE


## Dizionario stabile per la firma della cache.
func to_dict() -> Dictionary:
	return {
		"compression": resolved_compression(),
		"mipmaps": mipmaps,
		"page_size": page_size,
		"extrude": extrude,
		"max_ln_height": max_ln_height,
		"max_texture_size": max_texture_size,
		"vram_budget_mb": vram_budget_mb,
	}
