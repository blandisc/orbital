import { h } from "../core/dom.js";
import { sized } from "../core/images.js";
import { fitLines } from "./ui.js";

// Del tamaño en que se ven (core/images.js): la foto de una cara (--person-photo) y la grande de su ficha (--person-head-photo).
const PHOTO_PX = 96;
const HEAD_PX = 140;

/**
 * Una cara del reparto o de quien la hizo (como CastMember del iPhone): su foto redonda (o sus iniciales), su nombre y su
 * papel («Dirección», o el personaje). A abre a la persona (person: foto, biografía y filmografía).
 */
const initials = (name) => String(name || "").split(/\s+/).filter(Boolean).slice(0, 2).map((w) => w[0]).join("").toUpperCase();

/** Varios personajes («Homer Simpson / Abe Simpson / Barney Gumble»): el primero y cuántos más. */
export function shortRole(role) {
  const parts = String(role).split(" / ").map((p) => p.trim()).filter(Boolean);
  return parts.length > 1 ? `${parts[0]} y\u00a0${parts.length - 1}\u00a0más` : String(role);
}

export function PersonChip(person, { onPress } = {}) {
  const photo = person.photo
    ? h("img", { class: "person-chip__photo", src: sized(person.photo, PHOTO_PX), alt: "", loading: "lazy", decoding: "async" })
    : h("span", { class: "person-chip__photo person-chip__photo--initials", "aria-hidden": "true" }, initials(person.name));
  if (person.photo) photo.addEventListener("error", () => photo.replaceWith(h("span", { class: "person-chip__photo person-chip__photo--initials" }, initials(person.name))));
  return h("button", { class: "person-chip", type: "button", tabindex: "-1", "aria-label": `${person.name}${person.role ? `, ${person.role}` : ""}`, onClick: onPress },
    photo, fitLines(h("strong", { class: "person-chip__name" }, person.name)) /* regla 16: «Denis Villeneuve» se cortaba con letra muy grande */, person.role ? h("span", { class: "person-chip__role" }, shortRole(person.role)) : null);
}

/** La persona arriba de su filmografía (list-screen): foto grande, de dónde es y su biografía (X, un clic o el dedo la despliegan). */
export function PersonHead(person, { onToggle } = {}) {
  return h("div", { class: "person-head" },
    person.photo ? h("img", { class: "person-head__photo", src: sized(person.photo, HEAD_PX), alt: "" }) : h("span", { class: "person-head__photo person-chip__photo--initials" }, initials(person.name)),
    h("div", { class: "person-head__text" },
      [person.born, person.place].filter(Boolean).length ? h("span", { class: "person-head__born" }, [person.born, person.place].filter(Boolean).join(" · ")) : null,
      person.biography ? h("p", { class: "person-head__bio", role: onToggle ? "button" : null, onClick: onToggle }, person.biography) : null));
}
