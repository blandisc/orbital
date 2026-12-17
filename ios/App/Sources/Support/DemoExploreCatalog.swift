import Foundation
import OrbitalCore

/// Muestra editorial del modo demo, con IMDb de docs/producto/explorar-recetas/premios.json.gz,
/// catalogo.mjs y listas/explorar.json. El mismo registro da el cartel, el título y la ficha.
enum DemoExploreCatalog {
    private typealias Film = (imdb: String, title: String)

    private static let seasons: [String: [Film]] = [
        "navidad": [("tt0170016", "How the Grinch Stole Christmas"), ("tt0039628", "Miracle on 34th Street"),
                    ("tt0038650", "It's a Wonderful Life"), ("tt0068373", "A Christmas Carol")],
        "sanvalentin": [("tt3783958", "La La Land"), ("tt0120338", "Titanic"), ("tt0117509", "Romeo + Juliet"),
                        ("tt0046250", "Roman Holiday"), ("tt0092890", "Dirty Dancing"), ("tt0034583", "Casablanca")],
        "verano": [("tt0073195", "Jaws"), ("tt0067803", "Summer of '42"), ("tt0053320", "A Summer Place"),
                   ("tt0382189", "My Summer of Love"), ("tt0092890", "Dirty Dancing")],
        "halloween": [("tt0094721", "Beetlejuice"), ("tt0087332", "Ghostbusters"), ("tt0070047", "The Exorcist"),
                      ("tt0075005", "The Omen"), ("tt5052448", "Get Out")],
        "muertos": [("tt2380307", "Coco"), ("tt2948372", "Soul"), ("tt0099653", "Ghost")]
    ]

    private static let genres: [Int: [Film]] = [
        28: [("tt1392190", "Mad Max: Fury Road"), ("tt1745960", "Top Gun: Maverick"), ("tt0172495", "Gladiator"),
             ("tt1074638", "Skyfall"), ("tt0468569", "The Dark Knight"), ("tt0848228", "The Avengers")],
        12: [("tt0082971", "Raiders of the Lost Ark"), ("tt0325980", "Pirates of the Caribbean: The Curse of the Black Pearl"),
             ("tt0107290", "Jurassic Park"), ("tt0454876", "Life of Pi"), ("tt0162222", "Cast Away")],
        16: [("tt0910970", "WALL-E"), ("tt0382932", "Ratatouille"), ("tt0245429", "Spirited Away"),
             ("tt0114709", "Toy Story"), ("tt0119698", "Princess Mononoke")],
        35: [("tt2278388", "The Grand Budapest Hotel"), ("tt1517268", "Barbie"), ("tt0449059", "Little Miss Sunshine"),
             ("tt0075686", "Annie Hall"), ("tt0087332", "Ghostbusters")],
        80: [("tt0068646", "The Godfather"), ("tt0407887", "The Departed"), ("tt0099685", "Goodfellas"),
             ("tt0110912", "Pulp Fiction"), ("tt0114814", "The Usual Suspects")],
        99: [("tt7775622", "Free Solo"), ("tt12888462", "My Octopus Teacher"), ("tt0428803", "March of the Penguins"),
             ("tt2870648", "Amy"), ("tt6333060", "Icarus"), ("tt0310793", "Bowling for Columbine")],
        18: [("tt2582802", "Whiplash"), ("tt0111161", "The Shawshank Redemption"), ("tt0108052", "Schindler's List"),
             ("tt0086879", "Amadeus"), ("tt0110357", "The Lion King")],
        10751: [("tt0266543", "Finding Nemo"), ("tt0126029", "Shrek"), ("tt0317705", "The Incredibles"),
                ("tt0058331", "Mary Poppins"), ("tt0096283", "My Neighbor Totoro")],
        14: [("tt0120737", "The Lord of the Rings: The Fellowship of the Ring"), ("tt0457430", "Pan's Labyrinth"),
             ("tt0304141", "Harry Potter and the Prisoner of Azkaban"), ("tt0101414", "Beauty and the Beast")],
        27: [("tt5052448", "Get Out"), ("tt0078748", "Alien"), ("tt0070047", "The Exorcist"),
             ("tt7784604", "Hereditary"), ("tt0075005", "The Omen")],
        9648: [("tt0071877", "Murder on the Orient Express"), ("tt1130884", "Shutter Island"), ("tt0071315", "Chinatown"),
               ("tt0167404", "The Sixth Sense"), ("tt0114814", "The Usual Suspects")],
        10749: [("tt0034583", "Casablanca"), ("tt0046250", "Roman Holiday"), ("tt0092890", "Dirty Dancing"),
                ("tt3783958", "La La Land"), ("tt0120338", "Titanic"), ("tt0066011", "Love Story")],
        878: [("tt1160419", "Dune"), ("tt2543164", "Arrival"), ("tt0133093", "The Matrix"),
              ("tt0083658", "Blade Runner"), ("tt1454468", "Gravity"), ("tt0076759", "Star Wars")],
        53: [("tt0102926", "The Silence of the Lambs"), ("tt6751668", "Parasite"), ("tt0073195", "Jaws"),
             ("tt1130884", "Shutter Island"), ("tt5052448", "Get Out")]
    ]

    // Selección de producción o distribución del sello, no un ranking en vivo.
    private static let studios: [Int: [Film]] = [
        41077: [("tt6710474", "Everything Everywhere All at Once"), ("tt4975722", "Moonlight"),
                ("tt7784604", "Hereditary"), ("tt13833688", "The Whale"), ("tt0470752", "Ex Machina")],
        3: [("tt0114709", "Toy Story"), ("tt0910970", "WALL-E"), ("tt0382932", "Ratatouille"),
            ("tt2380307", "Coco"), ("tt0266543", "Finding Nemo"), ("tt0317705", "The Incredibles")],
        10342: [("tt0096283", "My Neighbor Totoro"), ("tt0245429", "Spirited Away"),
                ("tt0119698", "Princess Mononoke"), ("tt6587046", "The Boy and the Heron")],
        420: [("tt4154796", "Avengers: Endgame"), ("tt1825683", "Black Panther"),
              ("tt0848228", "The Avengers"), ("tt9114286", "Black Panther: Wakanda Forever")],
        1: [("tt0076759", "Star Wars"), ("tt0082971", "Raiders of the Lost Ark"),
            ("tt2488496", "Star Wars: The Force Awakens"), ("tt0097576", "Indiana Jones and the Last Crusade")],
        3172: [("tt5052448", "Get Out"), ("tt2184339", "The Purge"), ("tt2582802", "Whiplash"),
               ("tt7349662", "BlacKkKlansman")],
        521: [("tt0126029", "Shrek"), ("tt0892769", "How to Train Your Dragon"),
              ("tt0312004", "Wallace & Gromit: The Curse of the Were-Rabbit"), ("tt1646971", "How to Train Your Dragon 2")],
        90733: [("tt28607951", "Anora"), ("tt6751668", "Parasite"), ("tt17009710", "Anatomy of a Fall"),
                ("tt7322224", "Triangle of Sadness"), ("tt10944760", "Titane")]
    ]

    static func keyword(_ query: String) -> Int {
        1 + query.unicodeScalars.reduce(0) { $0 + Int($1.value) } % 997
    }

    // Identificadores locales del simulador. El catálogo de películas no se duplica como series.
    private static func localID(_ film: Film) -> Int { 100_000_000 + (Int(film.imdb.dropFirst(2)) ?? 0) }
    private static let catalog: [Int: Film] = {
        var result: [Int: Film] = [:]
        for group in Array(seasons.values) + Array(genres.values) + Array(studios.values) {
            for film in group { result[localID(film)] = film }
        }
        return result
    }()

    // Solo para originales en inglés comprobados. Se usa la misma decisión de idioma que en TMDB.
    private static let originals: [String: Int] = [
        "tt1392190": 2015, "tt1745960": 2022, "tt0172495": 2000, "tt1074638": 2012, "tt0468569": 2008,
        "tt0848228": 2012, "tt0082971": 1981, "tt0910970": 2008, "tt2278388": 2014, "tt0068646": 1972,
        "tt7775622": 2018, "tt2582802": 2014, "tt0266543": 2003, "tt0120737": 2001, "tt5052448": 2017,
        "tt0071877": 1974, "tt0034583": 1942, "tt1160419": 2021, "tt0102926": 1991, "tt3783958": 2016,
        "tt0120338": 1997, "tt0117509": 1996, "tt0046250": 1953, "tt0092890": 1987, "tt0170016": 2000,
        "tt0039628": 1947, "tt0038650": 1946, "tt0068373": 1971, "tt6710474": 2022, "tt4975722": 2016,
        "tt7784604": 2018, "tt13833688": 2022, "tt0470752": 2014
    ]

    static func result(_ url: URL, path: String) -> JSON? {
        if let id = Int(url.lastPathComponent), let film = catalog[id], path.hasPrefix("/movie/") {
            if let year = originals[film.imdb] {
                return ["id": .int(id), "title": .string(film.title), "imdb_id": .string(film.imdb),
                        "original_language": "en", "original_title": .string(film.title), "release_date": .string("\(year)")]
            }
            return ["id": .int(id), "title": .string(film.title), "imdb_id": .string(film.imdb)]
        }
        guard path == "/discover/movie" || path == "/discover/tv",
              let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems else { return nil }
        func value(_ key: String) -> String? { query.first { $0.name == key }?.value }
        let movies = path == "/discover/movie"
        let films: [Film]
        // Solo Tmdb.studio. Los momentos por década, el filtro avanzado y las mezclas siguen su propio recorrido.
        if movies, let key = value("with_companies"), let id = Int(key), let picks = studios[id],
           value("sort_by") == "popularity.desc", value("vote_count.gte") == "50", value("page") == "1",
           query.allSatisfy({ ["with_companies", "sort_by", "vote_count.gte", "page", "language", "api_key"].contains($0.name) }) {
            films = picks
        } else if let key = value("with_keywords"), let id = Int(key),
           let season = Tmdb.seasons.first(where: { $0.queries.contains { keyword($0) == id } }),
           let picks = seasons[season.slug] {
            films = picks
        } else if let key = value("with_genres"), let id = Int(key),
                  value(movies ? "primary_release_year" : "first_air_date_year") != nil,
                  Tmdb.genres.contains(where: { (movies ? $0.movie : $0.tv) == id }) {
            films = genres[id] ?? []
        } else {
            return nil
        }
        guard movies else { return ["results": []] }
        let rows: [JSON] = films.enumerated().map { index, film in
            ["id": .int(localID(film)), "popularity": .int(100 - index)]
        }
        return ["results": .array(rows)]
    }
}
