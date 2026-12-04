#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
/// Arranca la extensión auxiliar (GC-B) con la API privada de NSExtension (ExtensionFoundation) y espera su respuesta.
/// `listo` recibe el userInfo de la respuesta, o un error en una palabra. Solo iPhone (iOS 26+), nunca el simulador.
@interface OrbitalLanzador : NSObject
+ (void)pedirConIdentificador:(NSString *)identificador
                         info:(NSDictionary *)info
                        listo:(void (^)(NSDictionary * _Nullable respuesta, NSString * _Nullable error))listo;
@end
NS_ASSUME_NONNULL_END
