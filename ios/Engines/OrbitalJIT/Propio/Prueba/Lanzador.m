#import "Lanzador.h"
#import <dlfcn.h>

// Los métodos privados de NSExtension (ExtensionFoundation). Se declaran en un protocolo y se llaman sobre la clase que
// devuelve NSClassFromString: no hay cabecera pública en iOS.
@protocol OrbitalExtensionPrivada <NSObject>
+ (nullable id)extensionWithIdentifier:(NSString *)identifier error:(NSError **)error;
- (void)beginExtensionRequestWithInputItems:(NSArray *)items completion:(void (^)(NSUUID *_Nullable, NSError *_Nullable))completion;
- (int)pidForRequestIdentifier:(NSUUID *)identifier;
- (void)setRequestCompletionBlock:(void (^)(NSUUID *, NSArray *))block;
- (void)setRequestCancellationBlock:(void (^)(NSUUID *, NSError *))block;
- (void)setRequestInterruptionBlock:(void (^)(NSUUID *))block;
@end

@implementation OrbitalLanzador

+ (void)pedirConIdentificador:(NSString *)identificador
                         info:(NSDictionary *)info
                        listo:(void (^)(NSDictionary *_Nullable, NSString *_Nullable))listo {
    dlopen("/System/Library/Frameworks/ExtensionFoundation.framework/ExtensionFoundation", RTLD_NOW);
    Class<OrbitalExtensionPrivada> clase = (Class<OrbitalExtensionPrivada>)NSClassFromString(@"NSExtension");
    if (!clase || ![(id)clase respondsToSelector:@selector(extensionWithIdentifier:error:)]) { listo(nil, @"sin-api"); return; }
    NSError *error = nil;
    id<OrbitalExtensionPrivada> extension = [clase extensionWithIdentifier:identificador error:&error];
    if (!extension) { listo(nil, [NSString stringWithFormat:@"sin-extension: %@", error.localizedDescription ?: @"?"]); return; }

    __block BOOL contestado = NO;
    void (^una)(NSDictionary *, NSString *) = ^(NSDictionary *r, NSString *e) {
        @synchronized (extension) { if (contestado) return; contestado = YES; }
        listo(r, e);
    };
    [extension setRequestCompletionBlock:^(NSUUID *uuid, NSArray *items) {
        NSExtensionItem *item = items.firstObject;
        una(item.userInfo ?: @{}, nil);
    }];
    [extension setRequestCancellationBlock:^(NSUUID *uuid, NSError *e) { una(nil, [NSString stringWithFormat:@"cancelado: %@", e.localizedDescription]); }];
    [extension setRequestInterruptionBlock:^(NSUUID *uuid) { una(nil, @"interrumpido"); }];

    NSExtensionItem *item = [NSExtensionItem new];
    item.userInfo = info;
    [extension beginExtensionRequestWithInputItems:@[item] completion:^(NSUUID *uuid, NSError *e) {
        if (!uuid) { una(nil, [NSString stringWithFormat:@"no-arranca: %@", e.localizedDescription ?: @"?"]); return; }
        NSLog(@"OrbitalLanzador: ayudante en el proceso %d", [extension pidForRequestIdentifier:uuid]);
    }];
}

@end
