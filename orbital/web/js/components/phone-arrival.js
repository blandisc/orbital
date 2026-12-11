import { h, mount } from "../core/dom.js";

/**
 * PA-1 (Fernando, 11 dic 2026: «una animación bonita, sencilla, minimalista y elegante para cuando mandas algo del celular a
 * la TV»), la mitad de la TV de una sola idea en las dos pantallas: en el iPhone el póster sube hacia la orilla y dice «En la
 * TV»; aquí entra desde abajo al centro, de un poco más chico a su tamaño mientras se aclara, con «Desde tu iPhone» en
 * turquesa debajo. A los dos segundos se va sola; luego, lo de siempre (el reproductor). Con movimiento reducido, solo se
 * funde. Llega con el evento `from-phone` del servidor, en cuanto el iPhone manda (antes de buscar la versión).
 */
export function createPhoneArrival() {
  const el = h("div", { class: "phone-arrival", hidden: true, role: "status", "aria-live": "polite" });
  el.addEventListener("animationend", (event) => {
    if (event.target === el && event.animationName === "phone-arrival-leave") { el.hidden = true; mount(el); }
  });

  /** { title, poster }: lo que llegó del iPhone. */
  function show({ title = "", poster = null } = {}) {
    mount(el,
      h("div", { class: "phone-arrival__card" },
        poster ? h("img", { class: "phone-arrival__poster", src: poster, alt: "", decoding: "async" })
          : h("div", { class: "phone-arrival__poster phone-arrival__poster--name" }, title),
        h("p", { class: "phone-arrival__from" }, "Desde tu iPhone")));
    el.setAttribute("aria-label", title ? `${title}, desde tu iPhone` : "Desde tu iPhone");
    el.hidden = false;
    el.classList.remove("phone-arrival--on");
    void el.offsetWidth; // que la entrada empiece otra vez si llegan dos seguidos
    el.classList.add("phone-arrival--on");
  }

  return { el, show };
}
